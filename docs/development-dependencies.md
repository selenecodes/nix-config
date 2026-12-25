# Python check dependencies

These dependencies run repository checks; they do not package or deploy an
application. `uv.lock` pins their resolved versions. The sandboxed Nix check
uses packages from `flake.lock`. The MCP, HTTPX2 and truststore versions in
`pyproject.toml` match the sidecar's existing runtime requirements.

| Dependency | Purpose | Maintainer / upstream | Licence |
|---|---|---|---|
| pytest | Test runner | [pytest-dev](https://github.com/pytest-dev/pytest) | MIT |
| pytest-cov | Branch-aware coverage | [pytest-dev](https://github.com/pytest-dev/pytest-cov) | MIT |
| AnyIO | In-memory asynchronous transport tests | [agronholm](https://github.com/agronholm/anyio) | MIT |
| MCP | Real protocol message types | [Model Context Protocol](https://github.com/modelcontextprotocol/python-sdk) | MIT |
| HTTPX2 | Import the sidecar's HTTP client | [HTTPX2](https://pypi.org/project/httpx2/) | BSD-3-Clause |
| truststore | Import the sidecar's TLS integration | [sethmlarson](https://github.com/sethmlarson/truststore) | MIT |
| Ruff | Python lint, source security, and format checks | [Astral](https://github.com/astral-sh/ruff) | MIT |
| Pyrefly 1.1.1 | Type checks | [Meta Platforms](https://github.com/pyrefly-org/pyrefly) | MIT |
| pip-audit | Dependency vulnerability checks | [pypa](https://github.com/pypa/pip-audit) | Apache-2.0 |

Packages come from PyPI; no third-party source is vendored in this repository.
These licences permit using the tools for development and testing.
`uv run pip-audit` found no known vulnerabilities on 2026-11-30.

The pre-push hook runs `just python-lint`, `just python-typecheck`, and
`just python-test` through `just verify`. Ruff enables all rules, including
preview rules. It formats at 88 columns, flags lines above 96 columns, and
limits cyclomatic complexity to 6. The project uses NumPy-style docstrings and
targets Python 3.12.

Pyrefly uses its strict preset and Python 3.12 for both scripts and tests. It
reports unreachable code, non-exhaustive matches, redundant casts, and
unnecessary comparisons as errors. It does not report unresolved imports.

Run the dependency audit from the repository root:

```sh
uv run --locked pip-audit
```

Ruff replaces Pylint and Bandit for this repository, not rule for rule. The
process-launch exceptions in the scripts cover operator-controlled Docker and
Squid commands invoked without a shell. Run `pip-audit` separately: Ruff
checks source code, not known vulnerabilities in dependencies.
