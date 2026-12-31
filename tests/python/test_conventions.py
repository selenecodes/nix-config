"""Check test source conventions that evaluation discards."""

import ast
import re
from pathlib import Path

from conftest import ROOT

TESTS = ROOT / "tests"


def _check_comment(path: Path, lines: list[str], index: int) -> None:
    """Require both the subject and the reason for a test."""
    start = index
    while start and lines[start - 1].lstrip().startswith("#"):
        start -= 1
    comment = " ".join(line.strip().removeprefix("# ") for line in lines[start:index])
    assert re.search(r"This test tests .+ to ensure .+", comment), (path, index + 1)


# This test tests Python declarations to ensure decorators cannot hide undocumented cases.
def test_python_tests_explain_their_purpose() -> None:
    """Use the first decorator as the beginning of a Python test."""
    for path in TESTS.rglob("test_*.py"):
        source = path.read_text(encoding="utf-8")
        for node in ast.walk(ast.parse(source)):
            if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)) and (
                node.name.startswith("test_")
            ):
                start = node.decorator_list[0] if node.decorator_list else node
                _check_comment(path, source.splitlines(), start.lineno - 1)


# This test tests suite declarations to ensure generated and installer cases have a rationale.
def test_nix_and_installer_cases_explain_their_purpose() -> None:
    """Check the declaration styles used by the repository."""
    declaration = re.compile(
        r'\s*(?:test[A-Z]\w*\s*=|lib\.nameValuePair "test[A-Z]|run_installer_case \w+)'
    )
    for path in [*TESTS.rglob("*.nix"), *TESTS.rglob("*.sh")]:
        lines = path.read_text(encoding="utf-8").splitlines()
        for index, line in enumerate(lines):
            if declaration.match(line):
                _check_comment(path, lines, index)


# This test tests literal assertions to ensure constant comparisons cannot fill coverage gaps.
def test_nix_suites_reject_trivial_placeholders() -> None:
    """Reject obvious placeholders while leaving behavioral quality to review."""
    constant = re.compile(
        r"\bexpr\s*=\s*(true|false|null|\d+|\[\s*\]|\{\s*\})\s*;"
        r"\s*expected\s*=\s*\1\s*;"
    )
    for path in TESTS.rglob("*.nix"):
        assert not constant.search(path.read_text(encoding="utf-8")), path
