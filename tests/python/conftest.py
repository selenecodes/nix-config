"""Load the deployment scripts without changing their standalone entry points."""

import importlib.util
from pathlib import Path
from types import ModuleType

import pytest

ROOT = Path(__file__).resolve().parents[2]
STACK = ROOT / "docker/stacks/bifrost"


def load_script(path: Path) -> ModuleType:
    """Import one script for tests without executing its CLI."""
    spec = importlib.util.spec_from_file_location(path.stem, path)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


@pytest.fixture
def launcher() -> ModuleType:
    """Return an isolated launcher module."""
    return load_script(STACK / "start.py")


@pytest.fixture
def policy() -> ModuleType:
    """Return an isolated egress-policy module."""
    return load_script(STACK / "docker/egress/policy.py")


@pytest.fixture
def gitlab() -> ModuleType:
    """Return an isolated GitLab bridge module."""
    return load_script(STACK / "docker/gitlab-mcp/bridge.py")


@pytest.fixture
def anyio_backend() -> str:
    """Use asyncio, matching the sidecar runtime."""
    return "asyncio"
