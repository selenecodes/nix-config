"""Exercise the egress allowlist, validation and redacted CLI failures."""

import json
import os
import runpy
import sys
from pathlib import Path
from types import ModuleType
from unittest.mock import Mock

import pytest
from conftest import STACK


# This test tests endpoint normalization to ensure environment references and explicit
# URLs agree.
@pytest.mark.parametrize(
    ("url", "expected"),
    [
        ("https://EXAMPLE.com./path", ("example.com", 443)),
        ("http://example.com", ("example.com", 80)),
        ("https://example.com:8443", ("example.com", 8443)),
        ("env.ENDPOINT", ("example.com", 443)),
    ],
)
def test_endpoint_normalizes_hosts_and_resolves_environment(
    policy: ModuleType, url: str, expected: tuple[str, int]
) -> None:
    """Normalize explicit endpoints and resolve environment references."""
    assert policy.endpoint(url, {"ENDPOINT": "https://example.com"}) == expected


# This test tests untrusted destinations to ensure malformed input cannot inject proxy
# rules.
@pytest.mark.parametrize(
    "url",
    [
        None,
        1,
        "",
        "env.MISSING",
        "https://exam ple.com",
        "ftp://example.com",
        "https://u:p@example.com",
        "https://example.com/#fragment",
        "https:///path",
        "https://-bad.example",
        "https://bad-.example",
        "https://bad..example",
        "https://" + "a" * 64 + ".com",
        "https://127.0.0.1",
        "https://[::1]",
        "https://localhost",
        "http://gitlab-mcp:8000/mcp",
        "https://host.docker.internal",
        "https://example.com:0",
        "https://example.com:65536",
    ],
)
def test_endpoint_rejects_untrusted_destinations(
    policy: ModuleType, url: object
) -> None:
    """Reject malformed URLs, injected directives and internal destinations."""
    with pytest.raises(ValueError, match=r"[Ee]ndpoint|[Pp]ort|Internal hosts"):
        policy.endpoint(url, {})


# This test tests the deployment allowlist to ensure only deployed destinations receive
# access.
def test_allowlist_matches_deployed_destinations(policy: ModuleType) -> None:
    """Derive only the destinations used by the checked-in deployment."""
    config = json.loads((STACK / "docker/bifrost/config.json").read_text())
    assert policy.allowed_destinations(config, {}) == {
        ("api.anthropic.com", 443),
        ("apim.datalab-01.azure.grid.rws.nl", 443),
        ("login.microsoftonline.com", 443),
        ("mcp.context7.com", 443),
        ("mcp.grep.app", 443),
        ("sigrid-says.com", 443),
        ("gitlab.at.rws.nl", 443),
    }


# This test tests key and alias selection to ensure disabled routes cannot widen network
# access.
def test_allowlist_skips_disabled_routes(policy: ModuleType) -> None:
    """Include only enabled, routable providers, keys, aliases and MCP clients."""
    no_models: list[str] = []
    no_alias_settings: dict[str, str] = {}
    config = {
        "providers": {
            "disabled": {"enabled": False},
            "empty": {
                "keys": [{"enabled": False, "models": ["x"]}, {"models": no_models}]
            },
            "custom": {
                "network_config": {"base_url": "https://base.example"},
                "keys": [
                    {
                        "models": ["x"],
                        "aliases": {
                            "x": {"endpoint": "https://alias.example"},
                            "unused": {"endpoint": "https://unused.example"},
                            "plain": "x",
                            "empty": no_alias_settings,
                        },
                    }
                ],
            },
            "azure": {
                "network_config": {"base_url": "https://base.example"},
                "keys": [
                    {
                        "value": "synthetic",
                        "models": ["*"],
                        "azure_key_config": {"endpoint": "https://azure.example"},
                        "aliases": {"y": {"endpoint": "https://wildcard.example"}},
                    }
                ],
            },
        },
        "mcp": {
            "client_configs": [
                {"enabled": False},
                {"is_enabled": False},
                {"connection_type": "stdio"},
                {"connection_string": "https://mcp.example"},
            ]
        },
    }
    assert policy.allowed_destinations(config, {}) == {
        (host + ".example", 443)
        for host in ["base", "alias", "azure", "wildcard", "mcp"]
    }
    assert policy.allowed_destinations({}, {}) == set()


# This test tests a missing provider URL to ensure unknown hosts fail closed.
def test_provider_requires_explicit_url(policy: ModuleType) -> None:
    """Fail closed rather than silently guessing a provider's outbound host."""
    with pytest.raises(ValueError, match="explicit"):
        policy.allowed_destinations(
            {"providers": {"custom": {"keys": [{"models": ["x"]}]}}}, {}
        )


# This test tests default-deny policy rendering to ensure each destination is limited to
# its own port.
def test_render_default_deny(policy: ModuleType) -> None:
    """Pair hosts with their ports, deny other traffic, and redact sensitive logs."""
    rendered = policy.render_squid_config({("z.example", 443), ("a.example", 8443)})
    assert "acl host_0 dstdomain -n a.example" in rendered
    assert "acl port_0 port 8443" in rendered
    assert "acl pair_0 all-of host_0 port_0" in rendered
    assert (
        rendered.index("deny !configured_destination")
        < rendered.index("deny forbidden_addresses")
        < rendered.index("allow configured_destination")
    )
    assert rendered.endswith("http_access deny all\n")
    assert "%ru" not in rendered
    assert "%{Authorization}" not in rendered
    assert "cache_log /dev/null" in rendered
    assert "configured_destination" not in policy.render_squid_config(set())


# This test tests host validation during rendering to ensure noncanonical input cannot
# bypass validation.
def test_render_rejects_noncanonical_host(policy: ModuleType) -> None:
    """Do not allow noncanonical destinations to bypass endpoint validation."""
    with pytest.raises(ValueError, match="Noncanonical"):
        policy.render_squid_config({("EXAMPLE.com", 443)})


# This test tests policy check mode to ensure checking policy never starts Squid.
@pytest.mark.parametrize("check", [True, False])
def test_policy_cli_starts_squid_only_outside_check_mode(
    policy: ModuleType, tmp_path: Path, monkeypatch: pytest.MonkeyPatch, *, check: bool
) -> None:
    """Write the policy in both modes and launch Squid only outside check mode."""
    config = tmp_path / "config.json"
    config.write_text("{}")
    output = tmp_path / "output/squid.conf"
    monkeypatch.setattr(
        sys,
        "argv",
        [
            "policy.py",
            "--config",
            str(config),
            "--output",
            str(output),
            *(["--check"] if check else []),
        ],
    )
    execute = Mock()
    monkeypatch.setattr(os, "execvp", execute)
    policy.main()
    assert output.read_text().endswith("http_access deny all\n")
    assert execute.call_count == (0 if check else 1)
    if not check:
        execute.assert_called_once_with("squid", ["squid", "-N", "-f", str(output)])


# This test tests policy CLI diagnostics to ensure endpoint credentials stay out of
# diagnostics.
@pytest.mark.parametrize("failure", [PermissionError, ValueError])
def test_policy_cli_redacts_errors(
    monkeypatch: pytest.MonkeyPatch,
    capsys: pytest.CaptureFixture[str],
    failure: type[Exception],
) -> None:
    """Report operator guidance without exposing endpoint credentials."""
    monkeypatch.setattr(sys, "argv", ["policy.py", "--check"])

    def fail(_: Path) -> str:
        message = "synthetic-secret"
        raise failure(message)

    monkeypatch.setattr(Path, "read_text", fail)
    with pytest.raises(SystemExit, match="1"):
        runpy.run_path(str(STACK / "docker/egress/policy.py"), run_name="__main__")
    assert "synthetic-secret" not in capsys.readouterr().err
