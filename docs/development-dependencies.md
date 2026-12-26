# Check Python code and dependencies

Run `just verify` from the repository root. The pre-push hook runs the same command.
The Python checks use Python 3.12 and NumPy-style docstrings.

| Command | Function |
| --- | --- |
| `just python-lint` | Checks the source code and format with Ruff. |
| `just python-typecheck` | Checks types with Pyrefly. |
| `just python-test` | Runs the [gateway tests](../tests/README.md#run-the-gateway-tests). |

## Check for known vulnerabilities

Run the dependency audit separately from the source checks.

```sh
uv run --locked pip-audit
```

On 2026-11-30, `uv run pip-audit` reported no known vulnerabilities.

## Check the rules

Ruff replaces Pylint and Bandit with its own rules.
The configuration enables all Ruff rules, including preview rules.
Ruff formats code at 88 columns and reports lines longer than 96 columns.
The maximum cyclomatic complexity is 6.
The scripts permit specific Docker and Squid commands under operator control.
These commands run without a shell.

Pyrefly uses the strict preset for scripts and tests.
It reports unreachable code, incomplete matches, redundant casts, and unnecessary comparisons as errors.
It ignores unresolved imports.

## Find package versions and licences

The file `uv.lock` specifies the exact PyPI versions for local checks.
The Nix sandbox uses packages from `flake.lock`.
The versions of MCP, HTTPX2, and truststore in `pyproject.toml` match the GitLab sidecar requirements.
The repository stores no copies of these third-party packages.
Their licences permit development and testing.

| Dependency | Purpose | Maintainer / upstream | Licence |
|---|---|---|---|
| pytest | Test runner | [pytest-dev](https://github.com/pytest-dev/pytest) | MIT |
| pytest-cov | Measures which branches the tests cover | [pytest-dev](https://github.com/pytest-dev/pytest-cov) | MIT |
| AnyIO | Tests messages passed in memory | [agronholm](https://github.com/agronholm/anyio) | MIT |
| MCP | Provides the MCP message types for tests | [Model Context Protocol](https://github.com/modelcontextprotocol/python-sdk) | MIT |
| HTTPX2 | Loads the HTTP client for the sidecar | [HTTPX2](https://pypi.org/project/httpx2/) | BSD-3-Clause |
| truststore | Loads TLS support for the sidecar | [sethmlarson](https://github.com/sethmlarson/truststore) | MIT |
| Ruff | Python lint, source security, and format checks | [Astral](https://github.com/astral-sh/ruff) | MIT |
| Pyrefly 1.1.1 | Type checks | [Meta Platforms](https://github.com/pyrefly-org/pyrefly) | MIT |
| pip-audit | Dependency vulnerability checks | [pypa](https://github.com/pypa/pip-audit) | Apache-2.0 |
