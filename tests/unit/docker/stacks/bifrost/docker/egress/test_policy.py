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


@pytest.mark.parametrize(
    ("url", "expected"),
    [
        ("https://EXAMPLE.com./path", ("example.com", 443)),
        ("http://example.com", ("example.com", 80)),
        ("https://example.com:8443", ("example.com", 8443)),
        ("env.ENDPOINT", ("example.com", 443)),
    ],
)
def test_endpoint_normalizes_host_port_and_environment_reference(
    policy: ModuleType, url: str, expected: tuple[str, int]
) -> None:
    """Test valid endpoints to ensure each becomes one normalized host and port."""
    assert policy.endpoint(url, {"ENDPOINT": "https://example.com"}) == expected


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
    """Test malformed and internal URLs to ensure none of them reaches the allowlist."""
    with pytest.raises(ValueError, match=r"[Ee]ndpoint|[Pp]ort|Internal hosts"):
        policy.endpoint(url, {})


def test_repository_config_allows_only_expected_destinations(
    policy: ModuleType,
) -> None:
    """Test the real configuration to ensure it opens only the expected destinations."""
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


def test_allowlist_includes_only_enabled_and_routable_entries(
    policy: ModuleType,
) -> None:
    """Test a mixed configuration to ensure unused entries open no destination."""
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


def test_provider_without_explicit_url_is_rejected(policy: ModuleType) -> None:
    """Test a provider without a URL to ensure the policy never guesses a host."""
    with pytest.raises(ValueError, match="explicit"):
        policy.allowed_destinations(
            {"providers": {"custom": {"keys": [{"models": ["x"]}]}}}, {}
        )


def test_rendered_policy_denies_by_default_and_hides_sensitive_logs(
    policy: ModuleType,
) -> None:
    """Test the Squid policy to ensure it denies other traffic and logs no secrets."""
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


def test_render_rejects_noncanonical_host(policy: ModuleType) -> None:
    """Test a host in capitals to ensure rendering cannot bypass endpoint validation."""
    with pytest.raises(ValueError, match="Noncanonical"):
        policy.render_squid_config({("EXAMPLE.com", 443)})


@pytest.mark.parametrize("check", [True, False])
def test_policy_cli_starts_squid_only_outside_check_mode(
    policy: ModuleType, tmp_path: Path, monkeypatch: pytest.MonkeyPatch, *, check: bool
) -> None:
    """Test both CLI modes to ensure a check writes the policy but starts nothing."""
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


@pytest.mark.parametrize("failure", [PermissionError, ValueError])
def test_policy_cli_hides_secrets_in_errors(
    monkeypatch: pytest.MonkeyPatch,
    capsys: pytest.CaptureFixture[str],
    failure: type[Exception],
) -> None:
    """Test failing reads to ensure credentials do not appear in the error output."""
    monkeypatch.setattr(sys, "argv", ["policy.py", "--check"])

    def fail(_: Path) -> str:
        message = "synthetic-secret"
        raise failure(message)

    monkeypatch.setattr(Path, "read_text", fail)
    with pytest.raises(SystemExit, match="1"):
        runpy.run_path(str(STACK / "docker/egress/policy.py"), run_name="__main__")
    assert "synthetic-secret" not in capsys.readouterr().err
