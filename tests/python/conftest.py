"""Load the deployment scripts without changing their standalone entry points."""

import importlib.util
from pathlib import Path
from types import ModuleType

import pytest

ROOT = Path(__file__).resolve().parents[2]
STACK = ROOT / "docker/stacks/bifrost"


def _load_script(path: Path) -> ModuleType:
    """
    Import one script for tests without executing its CLI.

    Returns
    -------
    The isolated module loaded from the script.
    """
    spec = importlib.util.spec_from_file_location(path.stem, path)
    assert spec is not None
    assert spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


@pytest.fixture
def launcher(monkeypatch: pytest.MonkeyPatch) -> ModuleType:
    """
    Load the launcher without real retry delays.

    Returns
    -------
    An isolated launcher module.
    """
    module = _load_script(STACK / "start.py")
    monkeypatch.setattr(module, "sleep", lambda _: None)
    return module


@pytest.fixture
def policy() -> ModuleType:
    """
    Load the egress policy.

    Returns
    -------
    An isolated policy module.
    """
    return _load_script(STACK / "docker/egress/policy.py")


@pytest.fixture
def gitlab() -> ModuleType:
    """
    Load the GitLab bridge.

    Returns
    -------
    An isolated bridge module.
    """
    return _load_script(STACK / "docker/gitlab-mcp/bridge.py")


@pytest.fixture
def anyio_backend() -> str:
    """
    Use asyncio, matching the sidecar runtime.

    Returns
    -------
    The AnyIO backend name.
    """
    return "asyncio"
