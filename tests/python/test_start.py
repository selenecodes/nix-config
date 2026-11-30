"""Test launcher identity selection without contacting Docker."""

import json
import os
import runpy
import subprocess
import sys
from pathlib import Path
from types import ModuleType
from unittest.mock import Mock

import pytest

STACK = Path(__file__).resolve().parents[2] / "docker/stacks/bifrost"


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
    """Create synthetic credentials and never touch the real home or daemon."""
    cert = tmp_path / "certs/gitlab-at-rws-nl-cert/git-rws-nl-mtls.pem"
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
    monkeypatch.setattr(Path, "home", classmethod(lambda cls: tmp_path))
    monkeypatch.setattr(
        sys,
        "argv",
        ["start.py", str(STACK / "compose.yml"), str(config), "4000", *map(str, paths)],
    )
    monkeypatch.setattr("time.sleep", lambda _: None)
    return tmp_path


@pytest.fixture
def docker(monkeypatch: pytest.MonkeyPatch) -> Mock:
    """Replace process launches so tests cannot start real containers."""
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
    assert mounted.stat().st_mode & 0o777 == 0o644
    command = docker.call_args.args[0]
    environment = docker.call_args.kwargs["env"]
    assert "--force-recreate" in command
    assert environment["GITLAB_PAT"] == "synthetic-GITLAB_PAT"
    assert not any("synthetic-" in arg for arg in command)
    assert not list(host.rglob(".env"))


def test_unchanged_config_does_not_recreate(
    launcher: ModuleType, host: Path, docker: Mock
) -> None:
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
        (host / "certs/gitlab-at-rws-nl-cert/git-rws-nl-mtls.pem").unlink()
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
    (host / "certs/gitlab-at-rws-nl-cert/git-rws-nl-mtls.pem").chmod(0o644)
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
def test_rejects_unsupported_docker(
    launcher: ModuleType, host: Path, docker: Mock, version: str
) -> None:
    """Reject engines that cannot provide the isolated bridge network."""
    docker.return_value.stdout = json.dumps(
        {"ServerVersion": version, "OperatingSystem": "NixOS"}
    )
    with pytest.raises((RuntimeError, ValueError)):
        launcher.main()
    assert docker.call_count == 1


def test_docker_readiness_timeout(
    launcher: ModuleType, host: Path, docker: Mock
) -> None:
    """Stop after the bounded daemon-readiness wait."""
    docker.return_value.returncode = 1
    with pytest.raises(RuntimeError, match="ready"):
        launcher.main()
    assert docker.call_count == 60


def test_docker_eventually_ready(
    launcher: ModuleType, host: Path, docker: Mock
) -> None:
    """Retry a transient daemon-readiness failure."""
    docker.side_effect = [
        subprocess.CompletedProcess([], 1),
        docker.return_value,
        docker.return_value,
    ]
    launcher.main()
    assert docker.call_count == 3


def test_secrets_eventually_ready(
    launcher: ModuleType, host: Path, docker: Mock, monkeypatch: pytest.MonkeyPatch
) -> None:
    """Wait for sops provisioning rather than deploying with missing secrets."""
    secret = host / "GITLAB_PAT"
    secret.unlink()
    monkeypatch.setattr("time.sleep", lambda _: secret.write_text("synthetic-token"))
    launcher.main()
    assert docker.call_args.kwargs["env"]["GITLAB_PAT"] == "synthetic-token"


def test_cli_redacts_failures(
    host: Path, docker: Mock, capsys: pytest.CaptureFixture[str]
) -> None:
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
    with pytest.raises(OSError):
        launcher._atomic_write(marker, b"new", 0o600)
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
