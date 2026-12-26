# Python check dependencies

Use these Python tools to check changes to the repository. For local checks,
`uv.lock` records the exact package versions. The Nix sandbox uses packages
from `flake.lock`. The MCP, HTTPX2, and truststore versions in
`pyproject.toml` match the GitLab sidecar's runtime requirements.

| Dependency | Purpose | Maintainer / upstream | Licence |
|---|---|---|---|
| pytest | Test runner | [pytest-dev](https://github.com/pytest-dev/pytest) | MIT |
| pytest-cov | Measures which branches the tests cover | [pytest-dev](https://github.com/pytest-dev/pytest-cov) | MIT |
| AnyIO | Tests messages passed in memory | [agronholm](https://github.com/agronholm/anyio) | MIT |
| MCP | Provides the MCP message types for tests | [Model Context Protocol](https://github.com/modelcontextprotocol/python-sdk) | MIT |
| HTTPX2 | Import the sidecar's HTTP client | [HTTPX2](https://pypi.org/project/httpx2/) | BSD-3-Clause |
| truststore | Import the sidecar's TLS integration | [sethmlarson](https://github.com/sethmlarson/truststore) | MIT |
| Ruff | Python lint, source security, and format checks | [Astral](https://github.com/astral-sh/ruff) | MIT |
| Pyrefly 1.1.1 | Type checks | [Meta Platforms](https://github.com/pyrefly-org/pyrefly) | MIT |
| pip-audit | Dependency vulnerability checks | [pypa](https://github.com/pypa/pip-audit) | Apache-2.0 |

The packages come from PyPI and live outside this repository. Their licences
allow development and testing.
`uv run pip-audit` found no known vulnerabilities on 2026-11-30.

## What runs before a push

The pre-push hook runs `just python-lint`, `just python-typecheck`, and
`just python-test` through `just verify`. Ruff enables all rules, including
preview rules. It formats at 88 columns, flags lines above 96 columns, and
sets a cyclomatic complexity limit of 6 to keep branching manageable. The project uses NumPy-style docstrings and
targets Python 3.12.

Pyrefly uses its strict preset and Python 3.12 for both scripts and tests. It
reports unreachable code, non-exhaustive matches, redundant casts, and
unnecessary comparisons as errors. It does not report unresolved imports.

## Check for known vulnerabilities

Run the dependency audit from the repository root:

```sh
uv run --locked pip-audit
```

Run this audit separately from Ruff, which checks Python source. Ruff takes
the place of Pylint and Bandit and uses its own rules. The scripts allow
specific process calls that run Docker and Squid commands under operator
control without a shell.
