"""Reconcile the Compose stack without writing decrypted credentials to disk."""

import hashlib
import json
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path


def _runtime_user(info: dict[str, str]) -> str:
    """Select the launcher user's identity, or root inside Docker Desktop.

    Parameters
    ----------
    info
        Docker daemon information, including its operating system.

    Returns
    -------
    str
        Numeric UID:GID for the application containers.
    """
    if "Docker Desktop" in info["OperatingSystem"]:
        return "0:0"
    return f"{os.getuid()}:{os.getgid()}"


def _atomic_write(path: Path, contents: bytes, mode: int) -> None:
    """Replace a state file atomically, removing temporary files on failure.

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
            os.chmod(temporary_name, mode)
            os.replace(temporary_name, path)
        finally:
            temporary_name.unlink(missing_ok=True)


def main() -> None:
    secret_names = json.loads(Path(__file__).with_name("credentials.json").read_text())
    compose, config, port, *secret_paths = sys.argv[1:]
    if len(secret_paths) != len(secret_names):
        raise ValueError(f"Expected {len(secret_names)} sops-nix secret paths")
    home = Path.home()
    cert = home / "certs/gitlab-at-rws-nl-cert/git-rws-nl-mtls.pem"
    azure = home / ".azure"
    if not cert.is_file() or not azure.is_dir():
        raise FileNotFoundError("GitLab client PEM or Azure CLI cache is missing")
    if cert.stat().st_mode & 0o077:
        raise PermissionError(
            "GitLab client PEM must not be readable by group or others"
        )

    for _ in range(60):
        if all(Path(path).is_file() for path in secret_paths):
            break
        time.sleep(2)
    else:
        raise FileNotFoundError("sops-nix credentials are not provisioned")

    environment = os.environ.copy()
    environment.update(
        zip(
            secret_names,
            (Path(path).read_text().rstrip("\n") for path in secret_paths),
            strict=True,
        )
    )
    if not all(environment[name] for name in secret_names):
        raise ValueError("An encrypted credential is empty")
    # Docker Desktop cannot bind-mount /nix/store into its Linux VM. The JSON
    # contains only public configuration; secret references use env.* at runtime.
    config_dir = home / ".local/share/bifrost-compose"
    config_dir.mkdir(mode=0o700, parents=True, exist_ok=True)
    mounted_config = config_dir / "config.json"
    applied_config = config_dir / "applied-config.sha256"
    contents = Path(config).read_bytes()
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

    environment.update(
        BIFROST_PORT=port,
        BIFROST_CONFIG_HOST=str(mounted_config),
        GITLAB_CLIENT_CERT_HOST=str(cert),
        AZURE_CONFIG_HOST_DIR=str(azure),
        HOME=str(home),
    )
    docker = os.environ.get("BIFROST_DOCKER", "/usr/local/bin/docker")
    for _ in range(60):
        info = subprocess.run(
            [docker, "info", "--format", "{{json .}}"],
            capture_output=True,
            text=True,
            check=False,
        )
        if info.returncode == 0:
            daemon = json.loads(info.stdout)
            major = int(daemon["ServerVersion"].split(".", 1)[0])
            if major < 28:
                raise RuntimeError("This proxy requires Docker Engine 28 or newer")
            environment["BIFROST_USER"] = _runtime_user(daemon)
            break
        time.sleep(2)
    else:
        raise RuntimeError("Docker daemon did not become ready")

    # Do not pass secrets as arguments or run `docker compose config` into logs.
    command = [
        docker,
        "compose",
        "--project-directory",
        str(Path(compose).parent),
        "-f",
        compose,
        "up",
        "-d",
        "--build",
        "--remove-orphans",
        "--wait",
    ]
    if config_changed:
        command.append("--force-recreate")
    subprocess.run(
        command,
        env=environment,
        check=True,
    )
    if config_changed:
        _atomic_write(applied_config, digest, 0o600)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, ValueError, subprocess.CalledProcessError) as error:
        # Never print subprocess output/environment: Compose may echo credentials.
        print(f"Bifrost startup failed: {type(error).__name__}", file=sys.stderr)
        sys.exit(1)
