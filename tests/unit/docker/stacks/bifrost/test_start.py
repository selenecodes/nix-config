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

STACK = Path(__file__).resolve().parents[5] / "docker/stacks/bifrost"
PUBLIC_CONFIG_MODE = 0o644
DOCKER_READINESS_ATTEMPTS = 60


@pytest.mark.parametrize(
    ("operating_system", "expected"),
    [("NixOS", "1001:100"), ("Docker Desktop", "0:0")],
)
def test_runtime_user_matches_host_only_on_native_linux(
    monkeypatch: pytest.MonkeyPatch, operating_system: str, expected: str
) -> None:
    """Test both Docker platforms to ensure files in bind mounts get a usable owner."""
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


def test_launcher_writes_public_config_and_passes_secrets_by_environment(
    launcher: ModuleType, host: Path, docker: Mock
) -> None:
    """Test a normal start to ensure no command argument or .env file holds secrets."""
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
def test_unchanged_config_keeps_existing_containers(
    launcher: ModuleType, docker: Mock
) -> None:
    """Test a second start to ensure the gateway is not interrupted without a change."""
    launcher.main()
    launcher.main()
    assert "--force-recreate" not in docker.call_args.args[0]


@pytest.mark.parametrize("missing", ["cert", "azure", "secret"])
def test_missing_host_input_stops_before_docker_runs(
    launcher: ModuleType, host: Path, docker: Mock, missing: str
) -> None:
    """Test each missing input to ensure the launcher fails before it runs Docker."""
    if missing == "cert":
        (host / "certs/gitlab-at-rws-nl/git-rws-nl-mtls.pem").unlink()
    elif missing == "azure":
        (host / ".azure").rmdir()
    else:
        (host / "GITLAB_PAT").unlink()
    with pytest.raises(FileNotFoundError):
        launcher.main()
    docker.assert_not_called()


def test_publicly_readable_certificate_is_rejected(
    launcher: ModuleType, host: Path, docker: Mock
) -> None:
    """Test a readable PEM to ensure a key that others can read is never used."""
    (host / "certs/gitlab-at-rws-nl/git-rws-nl-mtls.pem").chmod(0o644)
    with pytest.raises(PermissionError):
        launcher.main()
    docker.assert_not_called()


def test_empty_secret_is_rejected(
    launcher: ModuleType, host: Path, docker: Mock
) -> None:
    """Test an empty secret to ensure the gateway never gets a blank credential."""
    (host / "GITLAB_PAT").write_text("\n")
    with pytest.raises(ValueError, match="empty"):
        launcher.main()
    docker.assert_not_called()


def test_wrong_number_of_secret_paths_is_rejected(
    launcher: ModuleType, monkeypatch: pytest.MonkeyPatch
) -> None:
    """Test missing arguments to ensure secrets never get the wrong names."""
    monkeypatch.setattr(sys, "argv", ["start.py", "compose", "config", "4000"])
    with pytest.raises(ValueError, match="secret paths"):
        launcher.main()


@pytest.mark.parametrize("version", ["27.5.0", "not-a-version"])
@pytest.mark.usefixtures("host")
def test_unsupported_docker_version_is_rejected(
    launcher: ModuleType, docker: Mock, version: str
) -> None:
    """Test old and unreadable versions to ensure the isolated network is available."""
    docker.return_value.stdout = json.dumps(
        {"ServerVersion": version, "OperatingSystem": "NixOS"}
    )
    with pytest.raises((RuntimeError, ValueError)):
        launcher.main()
    assert docker.call_count == 1


@pytest.mark.usefixtures("host")
def test_launcher_stops_waiting_when_docker_never_starts(
    launcher: ModuleType, docker: Mock
) -> None:
    """Test a Docker that stays down to ensure the launcher gives up at some point."""
    docker.return_value.returncode = 1
    with pytest.raises(RuntimeError, match="ready"):
        launcher.main()
    assert docker.call_count == DOCKER_READINESS_ATTEMPTS


@pytest.mark.usefixtures("host")
def test_launcher_retries_until_docker_is_ready(
    launcher: ModuleType, docker: Mock
) -> None:
    """Test a Docker that starts late to ensure one failed check is not fatal."""
    responses = [
        subprocess.CompletedProcess([], 1),
        docker.return_value,
        docker.return_value,
    ]
    docker.side_effect = responses
    launcher.main()
    assert docker.call_count == len(responses)


def test_launcher_waits_for_secrets_to_appear(
    launcher: ModuleType, host: Path, docker: Mock, monkeypatch: pytest.MonkeyPatch
) -> None:
    """Test a late secret to ensure the launcher waits for sops instead of failing."""
    secret = host / "GITLAB_PAT"
    secret.unlink()
    monkeypatch.setattr(
        launcher, "sleep", lambda _: secret.write_text("synthetic-token")
    )
    launcher.main()
    assert docker.call_args.kwargs["env"]["GITLAB_PAT"] == "synthetic-token"


@pytest.mark.usefixtures("host")
def test_launcher_cli_hides_secrets_in_errors(
    docker: Mock, capsys: pytest.CaptureFixture[str]
) -> None:
    """Test a failing Docker call to ensure the log names the error but not its text."""
    docker.side_effect = OSError("synthetic-secret-must-not-appear")
    with pytest.raises(SystemExit, match="1"):
        runpy.run_path(str(STACK / "start.py"), run_name="__main__")
    error = capsys.readouterr().err
    assert "OSError" in error
    assert "synthetic-secret" not in error


def test_failed_config_update_is_retried_on_next_start(
    launcher: ModuleType, host: Path, docker: Mock
) -> None:
    """Test a failed update to ensure the next start still recreates the containers."""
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


def test_existing_config_without_marker_recreates_containers(
    launcher: ModuleType, host: Path, docker: Mock
) -> None:
    """Test an old installation to ensure it is not assumed to be up to date."""
    config_dir = host / ".local/share/bifrost-compose"
    config_dir.mkdir(parents=True)
    (config_dir / "config.json").write_bytes((host / "source.json").read_bytes())
    launcher.main()
    assert "--force-recreate" in docker.call_args.args[0]


def test_failed_atomic_write_keeps_old_file_and_cleans_up(
    launcher: ModuleType, tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """Test a failed write to ensure the old file survives and nothing is left over."""
    marker = tmp_path / "applied-config.sha256"
    marker.write_bytes(b"previous")
    monkeypatch.setattr(os, "replace", Mock(side_effect=OSError("disk failure")))
    with pytest.raises(OSError, match="disk failure"):
        # Exercise the failure in the atomic write itself.
        launcher._atomic_write(marker, b"new", 0o600)  # ruff: ignore[private-member-access]
    assert marker.read_bytes() == b"previous"
    assert list(tmp_path.iterdir()) == [marker]


def test_modified_mounted_config_recreates_containers(
    launcher: ModuleType, host: Path, docker: Mock
) -> None:
    """Test an edited mounted config to ensure the deployed version is restored."""
    launcher.main()
    (host / ".local/share/bifrost-compose/config.json").write_text("modified")
    launcher.main()
    assert "--force-recreate" in docker.call_args.args[0]
