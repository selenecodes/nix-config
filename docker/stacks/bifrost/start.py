"""Reconcile the Compose stack without writing decrypted credentials to disk."""

import hashlib
import json
import os
import subprocess  # ruff: ignore[suspicious-subprocess-import] -- Docker is invoked without a shell.
import sys
import tempfile
from pathlib import Path
from time import sleep

MINIMUM_DOCKER_MAJOR = 28


def _runtime_user(info: dict[str, str], *, rootless: bool = False) -> str:
    """
    Select the launcher user's identity, or root where that maps to the user.

    Parameters
    ----------
    info
        Docker daemon information, including its operating system.
    rootless
        Whether rootless Podman runs the containers. Root inside them is the
        launcher user on the host.

    Returns
    -------
    str
        Numeric UID:GID for the application containers.
    """
    if rootless or "Docker Desktop" in info["OperatingSystem"]:
        return "0:0"
    return f"{os.getuid()}:{os.getgid()}"


def _atomic_write(path: Path, contents: bytes, mode: int) -> None:
    """
    Replace a state file atomically, removing temporary files on failure.

    Parameters
    ----------
    path
        Destination in an existing directory.
    contents
        Public configuration or its applied digest.
    mode
        POSIX permissions for the replacement file.
    """
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as temporary:
        temporary_name = Path(temporary.name)
        try:
            temporary.write(contents)
            temporary.flush()
            temporary_name.chmod(mode)
            temporary_name.replace(path)
        finally:
            temporary_name.unlink(missing_ok=True)


def _host_credentials(home: Path) -> tuple[Path, Path]:
    """
    Locate the private GitLab certificate and the Azure CLI cache.

    Returns
    -------
    Paths to the certificate and cache directory.

    Raises
    ------
    FileNotFoundError
        If either path is missing.
    PermissionError
        If the certificate is accessible to group or others.
    """
    cert = home / "certs/gitlab-at-rws-nl/git-rws-nl-mtls.pem"
    azure = home / ".azure"
    if not cert.is_file() or not azure.is_dir():
        message = "GitLab client PEM or Azure CLI cache is missing"
        raise FileNotFoundError(message)
    if cert.stat().st_mode & 0o077:
        message = "GitLab client PEM must not be readable by group or others"
        raise PermissionError(message)
    return cert, azure


def _secret_environment(names: list[str], paths: list[str]) -> dict[str, str]:
    """
    Wait for sops-nix and read the secrets without copying them to disk.

    Returns
    -------
    A copy of the environment with the provisioned credentials.

    Raises
    ------
    FileNotFoundError
        If the credential files do not appear within the retry window.
    ValueError
        If a credential is empty.
    """
    for _ in range(60):
        if all(Path(path).is_file() for path in paths):
            break
        sleep(2)
    else:
        message = "sops-nix credentials are not provisioned"
        raise FileNotFoundError(message)

    environment = os.environ.copy()
    environment.update(
        zip(
            names,
            (Path(path).read_text(encoding="utf-8").rstrip("\n") for path in paths),
            strict=True,
        )
    )
    if not all(environment[name] for name in names):
        message = "An encrypted credential is empty"
        raise ValueError(message)
    return environment


def _prepare_config(home: Path, source: Path) -> tuple[Path, Path, bytes, bool]:
    """
    Stage public JSON and determine whether it still needs to be deployed.

    Returns
    -------
    The config path, applied marker path, current digest, and change flag.
    """
    # Docker Desktop cannot bind-mount /nix/store into its Linux VM. The JSON
    # contains only public configuration; secret references use env.* at runtime.
    config_dir = home / ".local/share/bifrost-compose"
    config_dir.mkdir(mode=0o700, parents=True, exist_ok=True)
    mounted_config = config_dir / "config.json"
    applied_config = config_dir / "applied-config.sha256"
    contents = source.read_bytes()
    digest = hashlib.sha256(contents).hexdigest().encode("ascii")
    mounted_changed = (
        not mounted_config.exists() or mounted_config.read_bytes() != contents
    )
    config_changed = (
        mounted_changed
        or not applied_config.exists()
        or applied_config.read_bytes() != digest
    )
    if mounted_changed:
        _atomic_write(mounted_config, contents, 0o644)
    return mounted_config, applied_config, digest, config_changed


def _wait_for_docker(docker: str, *, rootless: bool) -> str:
    """
    Wait for a supported Docker daemon or rootless Podman.

    Returns
    -------
    The numeric UID:GID for runtime containers.

    Raises
    ------
    RuntimeError
        If Docker is not ready within the retry window or is too old.
    """
    for _ in range(60):
        info = subprocess.run(  # ruff: ignore[subprocess-without-shell-equals-true] -- Operator-selected Docker path.
            [docker, "info", "--format", "{{json .}}"],
            capture_output=True,
            text=True,
            check=False,
        )
        if info.returncode == 0:
            daemon = json.loads(info.stdout)
            # Podman reports its own version, and isolates internal networks itself.
            major = int(daemon["ServerVersion"].split(".", 1)[0])
            if not rootless and major < MINIMUM_DOCKER_MAJOR:
                message = "This proxy requires Docker Engine 28 or newer"
                raise RuntimeError(message)
            return _runtime_user(daemon, rootless=rootless)
        sleep(2)
    message = "Docker daemon did not become ready"
    raise RuntimeError(message)


def _build_with_podman(podman: str, compose_command: list[str]) -> None:
    """
    Build the images with Podman, because Compose would start BuildKit inside it.

    Parameters
    ----------
    podman
        Podman executable.
    compose_command
        Compose command up to, but not including, its subcommand.
    """
    # Without interpolation, the output contains variable names and no credentials.
    rendered = subprocess.run(  # ruff: ignore[subprocess-without-shell-equals-true] -- Fixed Compose arguments; no shell.
        [*compose_command, "config", "--no-interpolate", "--format", "json"],
        capture_output=True,
        text=True,
        check=True,
    )
    services = json.loads(rendered.stdout)["services"].values()
    builds = {
        service["image"]: service["build"] for service in services if "build" in service
    }
    for image, build in builds.items():
        context = Path(build["context"])
        subprocess.run(  # ruff: ignore[subprocess-without-shell-equals-true] -- Operator-selected Podman path.
            [
                podman,
                "--remote",
                "build",
                "--file",
                str(context / build["dockerfile"]),
                "--tag",
                image,
                str(context),
            ],
            check=True,
        )


def _deploy(
    compose: str, environment: dict[str, str], podman: str | None, *, recreate: bool
) -> None:
    """
    Build the images and start the Compose project.

    Parameters
    ----------
    compose
        Path to the Compose file.
    environment
        Environment for Compose, including the credentials.
    podman
        Podman executable, or None to let Docker build the images.
    recreate
        Whether running containers must be replaced.
    """
    # Do not pass secrets as arguments or run `docker compose config` into logs.
    compose_command = [
        environment["BIFROST_DOCKER"],
        "compose",
        "--project-directory",
        str(Path(compose).parent),
        "-f",
        compose,
    ]
    if podman is not None:
        _build_with_podman(podman, compose_command)
    command = [
        *compose_command,
        "up",
        "-d",
        "--build" if podman is None else "--no-build",
        "--remove-orphans",
        "--wait",
    ]
    if recreate:
        command.append("--force-recreate")
    subprocess.run(  # ruff: ignore[subprocess-without-shell-equals-true] -- Fixed Compose arguments; no shell.
        command,
        env=environment,
        check=True,
    )


def _credential_names(paths: list[str]) -> list[str]:
    """
    Read the manifest and check the number of supplied secret paths.

    Returns
    -------
    Environment variable names in credential-file order.

    Raises
    ------
    ValueError
        If the number of paths differs from the manifest.
    """
    secret_names = json.loads(
        Path(__file__).with_name("credentials.json").read_text(encoding="utf-8"),
    )
    if len(paths) != len(secret_names):
        message = f"Expected {len(secret_names)} sops-nix secret paths"
        raise ValueError(message)
    return secret_names


def main() -> None:
    """
    Reconcile the stack from the public config and provisioned secrets.

    Examples
    --------
    .. code-block:: console

       $ python start.py compose.yml config.json 4000 admin-file sigrid-file gitlab-file
    """
    compose, config, port, *secret_paths = sys.argv[1:]
    secret_names = _credential_names(secret_paths)
    home = Path.home()
    cert, azure = _host_credentials(home)
    environment = _secret_environment(secret_names, secret_paths)
    mounted_config, applied_config, digest, config_changed = _prepare_config(
        home,
        Path(config),
    )
    docker = os.environ.get("BIFROST_DOCKER", "/usr/local/bin/docker")
    podman = os.environ.get("BIFROST_PODMAN")
    environment.update(
        BIFROST_PORT=port,
        BIFROST_CONFIG_HOST=str(mounted_config),
        GITLAB_CLIENT_CERT_HOST=str(cert),
        AZURE_CONFIG_HOST_DIR=str(azure),
        HOME=str(home),
        BIFROST_DOCKER=docker,
        BIFROST_USER=_wait_for_docker(docker, rootless=podman is not None),
    )

    _deploy(compose, environment, podman, recreate=config_changed)
    if config_changed:
        _atomic_write(applied_config, digest, 0o600)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, ValueError, subprocess.CalledProcessError) as error:
        # Never print subprocess output/environment: Compose may echo credentials.
        sys.stderr.write(f"Bifrost startup failed: {type(error).__name__}\n")
        sys.exit(1)
