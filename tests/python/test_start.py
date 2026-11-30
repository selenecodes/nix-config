"""Test launcher identity selection without contacting Docker."""

import os
import runpy
from pathlib import Path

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
