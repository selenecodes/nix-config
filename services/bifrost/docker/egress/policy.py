"""Generate a default-deny Squid policy from operator-owned configuration."""

import argparse
import ipaddress
import json
import os
import re
import sys
from collections.abc import Iterable, Mapping
from pathlib import Path
from typing import Any
from urllib.parse import urlsplit

HOST = re.compile(r"[a-z0-9](?:[a-z0-9.-]*[a-z0-9])?\Z")
INTERNAL_GITLAB = "http://gitlab-mcp:8000/mcp"


def endpoint(value: object, environment: Mapping[str, str]) -> tuple[str, int]:
    """Resolve and validate an external HTTP(S) endpoint.

    Parameters
    ----------
    value
        Endpoint URL or an ``env.NAME`` reference. Non-string values are rejected.
    environment
        Environment variables used to resolve endpoint references.

    Returns
    -------
    destination
        Canonical hostname and port, using the scheme's default port if omitted.

    Raises
    ------
    ValueError
        If the URL is missing, unresolved, malformed, or targets an IP literal
        or a forbidden internal hostname.
    """
    if not isinstance(value, str) or not value:
        raise ValueError("An explicit endpoint URL is required")
    if value.startswith("env."):
        value = environment.get(value[4:], "")
    if not value or any(ord(character) <= 32 for character in value):
        raise ValueError("Unresolved or malformed endpoint URL")
    parsed = urlsplit(value)
    if (
        parsed.scheme not in ("http", "https")
        or parsed.username is not None
        or parsed.password is not None
        or parsed.fragment
    ):
        raise ValueError("Endpoint must be HTTP(S), without userinfo or fragment")
    host = (parsed.hostname or "").lower().rstrip(".")
    if not HOST.fullmatch(host) or any(
        not label or len(label) > 63 or label.startswith("-") or label.endswith("-")
        for label in host.split(".")
    ):
        raise ValueError("Invalid endpoint hostname")
    try:
        ipaddress.ip_address(host)
    except ValueError:
        pass
    else:
        raise ValueError("IP-literal endpoints are not allowed")
    if host in {
        "localhost",
        "host.docker.internal",
        "gateway.docker.internal",
        "egress-proxy",
        "gitlab-mcp",
    }:
        raise ValueError("Internal hosts cannot be egress destinations")
    port = (
        parsed.port
        if parsed.port is not None
        else (443 if parsed.scheme == "https" else 80)
    )
    if not 1 <= port <= 65535:
        raise ValueError("Invalid endpoint port")
    return host, port


def allowed_destinations(
    config: Mapping[str, Any], environment: Mapping[str, str]
) -> set[tuple[str, int]]:
    """Collect egress destinations from enabled providers and MCP clients.

    Parameters
    ----------
    config
        Operator-owned Bifrost configuration decoded from JSON.
    environment
        Environment variables used to resolve endpoint references.

    Returns
    -------
    destinations
        Unique hostname-port pairs, including required Azure authentication
        and GitLab sidecar destinations.

    Raises
    ------
    ValueError
        If a required endpoint is absent or fails endpoint validation.
    TypeError
        If configuration values have incompatible types.
    AttributeError
        If configuration sections do not provide the expected mapping methods.
    KeyError
        If a required configuration key is missing.
    """
    destinations: set[tuple[str, int]] = set()
    for name, provider in config.get("providers", {}).items():
        if provider.get("enabled") is False:
            continue
        keys = [
            key
            for key in provider.get("keys", [])
            if key.get("enabled") is not False and key.get("models")
        ]
        if not keys:
            continue
        base = provider.get("network_config", {}).get("base_url")
        if name != "azure" and not base:
            raise ValueError(
                f"Provider {name} needs an explicit network_config.base_url for egress policy"
            )
        if base:
            destinations.add(endpoint(base, environment))
        for key in keys:
            if name == "azure":
                destinations.add(
                    endpoint(
                        key.get("azure_key_config", {}).get("endpoint"), environment
                    )
                )
                if not key.get("value"):
                    destinations.add(("login.microsoftonline.com", 443))
            for alias_name, alias in key.get("aliases", {}).items():
                if (
                    isinstance(alias, dict)
                    and alias.get("endpoint")
                    and (alias_name in key["models"] or "*" in key["models"])
                ):
                    destinations.add(endpoint(alias["endpoint"], environment))
    for client in config.get("mcp", {}).get("client_configs", []):
        if client.get("enabled") is False or client.get("is_enabled") is False:
            continue
        if client.get("connection_type") == "stdio":
            continue
        value = client.get("connection_string")
        if value == INTERNAL_GITLAB:
            destinations.add(("gitlab.at.rws.nl", 443))
        else:
            destinations.add(endpoint(value, environment))
    return destinations


def render_squid_config(
    destinations: Iterable[tuple[str, int]], serve_bifrost: bool = False
) -> str:
    """Render a default-deny Squid configuration for approved destinations.

    Parameters
    ----------
    destinations
        Canonical hostname-port pairs to allow through the forward proxy.
    serve_bifrost
        Whether to also configure the incoming Bifrost gateway on port 8080.

    Returns
    -------
    configuration
        Squid configuration text with deterministically ordered destination
        rules and a trailing newline.

    Raises
    ------
    ValueError
        If a destination is invalid or is not in canonical form.
    """
    lines = [
        "http_port 3128",
        "visible_hostname bifrost-egress",
        "pid_filename /run/egress/squid.pid",
        "coredump_dir /run/egress",
        "cache deny all",
        "cache_store_log none",
        # Squid diagnostics can dump request headers; only the access format is safe.
        "cache_log /dev/null",
        # Never log URLs, headers, bodies, or credentials.
        "logformat egress %ts.%03tu %>a %rm %>rd:%>rP %>Hs",
        "access_log stdio:/dev/stdout egress",
        "shutdown_lifetime 1 seconds",
        "pinger_enable off",
        "http_access deny manager",
        "acl allowed_methods method CONNECT GET POST PUT PATCH DELETE HEAD OPTIONS",
        "http_access deny !allowed_methods",
        "acl forbidden_addresses dst 0.0.0.0/8 127.0.0.0/8 169.254.0.0/16 ::1/128 fe80::/10",
    ]
    if serve_bifrost:
        lines.extend(
            [
                "http_port 8080 accel vhost defaultsite=bifrost name=bifrost_ingress",
                "acl bifrost_ingress localport 8080",
                "acl CONNECT method CONNECT",
                "http_access deny bifrost_ingress CONNECT",
                "cache_peer bifrost parent 8080 0 no-query originserver name=bifrost_peer",
                "cache_peer_access bifrost_peer allow bifrost_ingress",
                "cache_peer_access bifrost_peer deny all",
                "never_direct allow bifrost_ingress",
                "always_direct allow !bifrost_ingress",
                "http_upgrade_request_protocols websocket allow bifrost_ingress",
                "http_upgrade_request_protocols WebSocket allow bifrost_ingress",
                "http_access allow bifrost_ingress",
            ]
        )
    pairs = []
    for index, (host, port) in enumerate(sorted(destinations)):
        if endpoint(f"https://{host}:{port}", {}) != (host, port):
            raise ValueError("Noncanonical policy destination")
        lines.extend(
            [
                f"acl host_{index} dstdomain -n {host}",
                f"acl port_{index} port {port}",
                f"acl pair_{index} all-of host_{index} port_{index}",
            ]
        )
        pairs.append(f"pair_{index}")
    if pairs:
        lines.extend(
            [
                "acl configured_destination any-of " + " ".join(pairs),
                # Deny unknown hosts before DNS lookup, including IP literals.
                "http_access deny !configured_destination",
                "http_access deny forbidden_addresses",
                "http_access allow configured_destination",
            ]
        )
    lines.append("http_access deny all")
    return "\n".join(lines) + "\n"


def main() -> None:
    """Write the egress policy and optionally replace this process with Squid.

    Notes
    -----
    Command-line arguments select the input configuration, output path, and
    optional Bifrost gateway. With ``--check``, write the policy without
    launching Squid.

    Raises
    ------
    OSError
        If reading or writing configuration files or launching Squid fails.
    ValueError
        If the JSON configuration or an endpoint is invalid.
    TypeError
        If configuration values have incompatible types.
    AttributeError
        If configuration sections do not provide the expected mapping methods.
    KeyError
        If a required configuration key is missing.
    """
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", type=Path, default=Path("/etc/bifrost/config.json"))
    parser.add_argument("--output", type=Path, default=Path("/run/egress/squid.conf"))
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--serve-bifrost", action="store_true")
    args = parser.parse_args()
    destinations = allowed_destinations(json.loads(args.config.read_text()), os.environ)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(render_squid_config(destinations, args.serve_bifrost))
    if not args.check:
        os.execvp("squid", ["squid", "-N", "-f", str(args.output)])


if __name__ == "__main__":
    try:
        main()
    except PermissionError:
        print(
            "Egress configuration must be readable by the configured BIFROST_UID/GID.",
            file=sys.stderr,
        )
        sys.exit(1)
    except (OSError, ValueError, TypeError, KeyError):
        print(
            "Egress policy rejected: check configured endpoint URLs and environment references.",
            file=sys.stderr,
        )
        sys.exit(1)
