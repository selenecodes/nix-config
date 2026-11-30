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
| Ruff | Python lint and format checks | [Astral](https://github.com/astral-sh/ruff) | MIT |
| Mypy | Type checks | [python](https://github.com/python/mypy) | MIT |
| Pylint | Static analysis | [pylint-dev](https://github.com/pylint-dev/pylint) | GPL-2.0-or-later |
| Bandit | Security analysis | [PyCQA](https://github.com/PyCQA/bandit) | Apache-2.0 |
| pip-audit | Dependency vulnerability checks | [pypa](https://github.com/pypa/pip-audit) | Apache-2.0 |

Packages come from PyPI; no third-party source is vendored in this repository.
These licences permit using the tools for development and testing.
`uv run pip-audit` found no known vulnerabilities on 2026-11-30.

Run the additional Python checks with:

```sh
uv run ruff check docker/stacks/bifrost tests/python
uv run ruff format --check tests/python
uv run mypy
uv run pylint docker/stacks/bifrost/start.py docker/stacks/bifrost/docker/egress/policy.py docker/stacks/bifrost/docker/gitlab-mcp/bridge.py
uv run bandit -r docker/stacks/bifrost
uv run pip-audit
```

The existing scripts have Pylint warnings for implicit file encodings and the
intentional redacted exception boundary (score: 9.87/10). Bandit reports five
low-severity process-launch warnings: importing `subprocess`, two shell-free
Docker invocations, and Squid's shell-free PATH lookup. Executables and paths
come from operator-owned deployment configuration and the container image;
there are no shell-expanded HTTP inputs. These warnings are not suppressed.
The commit hook runs runtime tests; the extra static and dependency checks
above are currently manual.
