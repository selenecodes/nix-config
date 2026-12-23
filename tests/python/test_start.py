"""Test launcher identity selection without contacting Docker."""

import json
import os
import runpy
import stat
import subprocess  # ruff: ignore[suspicious-subprocess-import] -- Docker calls are mocked.
import sys
from pathlib import Path
from types import ModuleType
from unittest.mock import Mock

import pytest

STACK = Path(__file__).resolve().parents[2] / "docker/stacks/bifrost"
PUBLIC_CONFIG_MODE = 0o644
DOCKER_READINESS_ATTEMPTS = 60


@pytest.mark.parametrize(
    ("operating_system", "expected"),
    [("NixOS", "1001:100"), ("Docker Desktop", "0:0")],
)
def test_runtime_user(
    monkeypatch: pytest.MonkeyPatch, operating_system: str, expected: str
) -> None:
    """Use the host identity only when bind mounts preserve Linux ownership."""
    monkeypatch.setattr(os, "getuid", lambda: 1001)
    monkeypatch.setattr(os, "getgid", lambda: 100)
    launcher = runpy.run_path(str(STACK / "start.py"))
    assert launcher["_runtime_user"]({"OperatingSystem": operating_system}) == expected


@pytest.fixture
def host(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Path:
    """
    Create synthetic credentials without touching the real home or daemon.

    Returns
    -------
    The temporary home directory.
    """
    cert = tmp_path / "certs/gitlab-at-rws-nl/git-rws-nl-mtls.pem"
    cert.parent.mkdir(parents=True)
    cert.write_text("synthetic PEM")
    cert.chmod(0o600)
    (tmp_path / ".azure").mkdir()
    config = tmp_path / "source.json"
    config.write_text('{"providers": {}}')
    names = json.loads((STACK / "credentials.json").read_text())
    paths = [tmp_path / name for name in names]
    for path in paths:
        path.write_text(f"synthetic-{path.name}\n")
    monkeypatch.setattr(Path, "home", classmethod(lambda _cls: tmp_path))
    monkeypatch.setattr(
        sys,
        "argv",
        ["start.py", str(STACK / "compose.yml"), str(config), "4000", *map(str, paths)],
    )
    return tmp_path


@pytest.fixture
def docker(monkeypatch: pytest.MonkeyPatch) -> Mock:
    """
    Replace process launches so tests cannot start real containers.

    Returns
    -------
    The mock replacing Docker process launches.
    """
    run = Mock(
        return_value=subprocess.CompletedProcess(
            [], 0, json.dumps({"ServerVersion": "28.0.1", "OperatingSystem": "NixOS"})
        )
    )
    monkeypatch.setattr(subprocess, "run", run)
    return run


def test_materializes_public_config_and_passes_secrets(
    launcher: ModuleType, host: Path, docker: Mock
) -> None:
    """Write only public JSON and pass credentials through the child environment."""
    launcher.main()
    mounted = host / ".local/share/bifrost-compose/config.json"
    assert mounted.read_bytes() == (host / "source.json").read_bytes()
    assert stat.S_IMODE(mounted.stat().st_mode) == PUBLIC_CONFIG_MODE
    command = docker.call_args.args[0]
    environment = docker.call_args.kwargs["env"]
    assert "--force-recreate" in command
    assert environment["GITLAB_PAT"] == "synthetic-GITLAB_PAT"
    assert not any("synthetic-" in arg for arg in command)
    assert not list(host.rglob(".env"))


@pytest.mark.usefixtures("host")
def test_unchanged_config_does_not_recreate(launcher: ModuleType, docker: Mock) -> None:
    """Keep existing containers when the deployed public JSON is unchanged."""
    launcher.main()
    launcher.main()
    assert "--force-recreate" not in docker.call_args.args[0]


@pytest.mark.parametrize("missing", ["cert", "azure", "secret"])
def test_missing_host_inputs(
    launcher: ModuleType, host: Path, docker: Mock, missing: str
) -> None:
    """Fail before deployment if a required host input is missing."""
    if missing == "cert":
        (host / "certs/gitlab-at-rws-nl/git-rws-nl-mtls.pem").unlink()
    elif missing == "azure":
        (host / ".azure").rmdir()
    else:
        (host / "GITLAB_PAT").unlink()
    with pytest.raises(FileNotFoundError):
        launcher.main()
    docker.assert_not_called()


def test_rejects_publicly_readable_pem(
    launcher: ModuleType, host: Path, docker: Mock
) -> None:
    """Reject a PEM that exposes its private key to other users."""
    (host / "certs/gitlab-at-rws-nl/git-rws-nl-mtls.pem").chmod(0o644)
    with pytest.raises(PermissionError):
        launcher.main()
    docker.assert_not_called()


def test_rejects_empty_secret(launcher: ModuleType, host: Path, docker: Mock) -> None:
    """Do not launch with an empty decrypted credential."""
    (host / "GITLAB_PAT").write_text("\n")
    with pytest.raises(ValueError, match="empty"):
        launcher.main()
    docker.assert_not_called()


def test_rejects_wrong_secret_count(
    launcher: ModuleType, monkeypatch: pytest.MonkeyPatch
) -> None:
    """Validate the shared credential argument contract."""
    monkeypatch.setattr(sys, "argv", ["start.py", "compose", "config", "4000"])
    with pytest.raises(ValueError, match="secret paths"):
        launcher.main()


@pytest.mark.parametrize("version", ["27.5.0", "not-a-version"])
@pytest.mark.usefixtures("host")
def test_rejects_unsupported_docker(
    launcher: ModuleType, docker: Mock, version: str
) -> None:
    """Reject engines that cannot provide the isolated bridge network."""
    docker.return_value.stdout = json.dumps(
        {"ServerVersion": version, "OperatingSystem": "NixOS"}
    )
    with pytest.raises((RuntimeError, ValueError)):
        launcher.main()
    assert docker.call_count == 1


@pytest.mark.usefixtures("host")
def test_docker_readiness_timeout(launcher: ModuleType, docker: Mock) -> None:
    """Stop after the bounded daemon-readiness wait."""
    docker.return_value.returncode = 1
    with pytest.raises(RuntimeError, match="ready"):
        launcher.main()
    assert docker.call_count == DOCKER_READINESS_ATTEMPTS


@pytest.mark.usefixtures("host")
def test_docker_eventually_ready(launcher: ModuleType, docker: Mock) -> None:
    """Retry a transient daemon-readiness failure."""
    responses = [
        subprocess.CompletedProcess([], 1),
        docker.return_value,
        docker.return_value,
    ]
    docker.side_effect = responses
    launcher.main()
    assert docker.call_count == len(responses)


def test_secrets_eventually_ready(
    launcher: ModuleType, host: Path, docker: Mock, monkeypatch: pytest.MonkeyPatch
) -> None:
    """Wait for sops provisioning rather than deploying with missing secrets."""
    secret = host / "GITLAB_PAT"
    secret.unlink()
    monkeypatch.setattr(
        launcher, "sleep", lambda _: secret.write_text("synthetic-token")
    )
    launcher.main()
    assert docker.call_args.kwargs["env"]["GITLAB_PAT"] == "synthetic-token"


@pytest.mark.usefixtures("host")
def test_cli_redacts_failures(docker: Mock, capsys: pytest.CaptureFixture[str]) -> None:
    """Never expose credential-bearing subprocess errors to launcher logs."""
    docker.side_effect = OSError("synthetic-secret-must-not-appear")
    with pytest.raises(SystemExit, match="1"):
        runpy.run_path(str(STACK / "start.py"), run_name="__main__")
    error = capsys.readouterr().err
    assert "OSError" in error
    assert "synthetic-secret" not in error


def test_failed_config_update_stays_pending(
    launcher: ModuleType, host: Path, docker: Mock
) -> None:
    """Force recreation on retry even after the host JSON was already replaced."""
    launcher.main()
    config_dir = host / ".local/share/bifrost-compose"
    marker = config_dir / "applied-config.sha256"
    applied = marker.read_bytes() if marker.exists() else b""
    (host / "source.json").write_text('{"providers": {"changed": {}}}')
    docker.side_effect = [
        docker.return_value,
        subprocess.CalledProcessError(1, "compose"),
    ]
    with pytest.raises(subprocess.CalledProcessError):
        launcher.main()
    assert marker.read_bytes() == applied
    docker.side_effect = None
    launcher.main()
    assert "--force-recreate" in docker.call_args.args[0]
    assert marker.read_bytes() != applied


def test_existing_config_without_marker_is_pending(
    launcher: ModuleType, host: Path, docker: Mock
) -> None:
    """Reconcile an old installation rather than assuming it was deployed."""
    config_dir = host / ".local/share/bifrost-compose"
    config_dir.mkdir(parents=True)
    (config_dir / "config.json").write_bytes((host / "source.json").read_bytes())
    launcher.main()
    assert "--force-recreate" in docker.call_args.args[0]


def test_atomic_write_failure_keeps_existing_state(
    launcher: ModuleType, tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """Leave the old marker intact and remove temporary files on write failure."""
    marker = tmp_path / "applied-config.sha256"
    marker.write_bytes(b"previous")
    monkeypatch.setattr(os, "replace", Mock(side_effect=OSError("disk failure")))
    with pytest.raises(OSError, match="disk failure"):
        # Exercise the failure in the atomic write itself.
        launcher._atomic_write(marker, b"new", 0o600)  # ruff: ignore[private-member-access]
    assert marker.read_bytes() == b"previous"
    assert list(tmp_path.iterdir()) == [marker]


def test_modified_mount_forces_recreation(
    launcher: ModuleType, host: Path, docker: Mock
) -> None:
    """Repair modified host JSON even when the applied digest matches the source."""
    launcher.main()
    (host / ".local/share/bifrost-compose/config.json").write_text("modified")
    launcher.main()
    assert "--force-recreate" in docker.call_args.args[0]


@pytest.fixture
def podman(docker: Mock, monkeypatch: pytest.MonkeyPatch) -> Mock:
    """
    Answer as rootless Podman behind the Docker client.

    Returns
    -------
    The mock replacing process launches.
    """
    rendered = {
        "services": {
            "init": {
                "image": "local/a:1",
                "build": {"context": "/s", "dockerfile": "a"},
            },
            "main": {
                "image": "local/a:1",
                "build": {"context": "/s", "dockerfile": "a"},
            },
            "proxy": {
                "image": "local/b:1",
                "build": {"context": "/s", "dockerfile": "b"},
            },
            "stock": {"image": "docker.io/library/nginx"},
        }
    }
    info = {"ServerVersion": "6.2.1", "OperatingSystem": "nixos"}

    def run(command: list[str], **_: object) -> subprocess.CompletedProcess[str]:
        output = rendered if "config" in command else info
        return subprocess.CompletedProcess(command, 0, json.dumps(output))

    docker.side_effect = run
    monkeypatch.setenv("BIFROST_PODMAN", "/podman")
    return docker


@pytest.mark.usefixtures("host")
def test_podman_builds_images_itself(launcher: ModuleType, podman: Mock) -> None:
    """Build each image once with Podman and start Compose without building."""
    launcher.main()
    commands = [call.args[0] for call in podman.call_args_list]
    builds = [command for command in commands if command[0] == "/podman"]
    assert [command[command.index("--tag") + 1] for command in builds] == [
        "local/a:1",
        "local/b:1",
    ]
    assert "--no-build" in commands[-1]
    assert "--build" not in commands[-1]
    assert podman.call_args.kwargs["env"]["BIFROST_USER"] == "0:0"


@pytest.mark.usefixtures("host")
def test_podman_never_sees_secrets_while_building(
    launcher: ModuleType, podman: Mock
) -> None:
    """Pass credentials only to the final Compose command, never to the builds."""
    launcher.main()
    *others, final = podman.call_args_list
    assert final.kwargs["env"]["GITLAB_PAT"] == "synthetic-GITLAB_PAT"
    assert all("env" not in call.kwargs for call in others)
    assert all("--no-interpolate" in c.args[0] for c in others if "config" in c.args[0])
