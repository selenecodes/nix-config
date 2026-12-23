"""Generate a default-deny Squid egress policy from operator-owned configuration."""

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
MAX_SPACE_OR_CONTROL = 32
MAX_DNS_LABEL_LENGTH = 63
MAX_PORT = 65535
# Rootless Podman's address for the host, which only an operator can give a name.
PODMAN_HOST_GATEWAY = "169.254.1.2"
INTERNAL_GITLAB = "http://gitlab-mcp:8000/mcp"
INTERNAL_HOSTS = frozenset(
    {
        "localhost",
        "host.docker.internal",
        "gateway.docker.internal",
        "egress-proxy",
        "gitlab-mcp",
        "bifrost",
        "ingress",
    }
)


def _external_host(host: str) -> str:
    """
    Normalize an external hostname.

    Returns
    -------
    The canonical hostname.

    Raises
    ------
    ValueError
        If the host is invalid, an IP literal, or internal.
    """
    host = host.lower().rstrip(".")
    if not HOST.fullmatch(host) or any(
        not label
        or len(label) > MAX_DNS_LABEL_LENGTH
        or label.startswith("-")
        or label.endswith("-")
        for label in host.split(".")
    ):
        message = "Invalid endpoint hostname"
        raise ValueError(message)
    try:
        ipaddress.ip_address(host)
    except ValueError:
        pass
    else:
        message = "IP-literal endpoints are not allowed"
        raise ValueError(message)
    if host in INTERNAL_HOSTS:
        message = "Internal hosts cannot be egress destinations"
        raise ValueError(message)
    return host


def endpoint(value: object, environment: Mapping[str, str]) -> tuple[str, int]:
    """
    Resolve and validate an external HTTP(S) endpoint.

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

    Examples
    --------
    >>> endpoint("https://example.org/mcp", {})
    ('example.org', 443)
    """
    if not isinstance(value, str) or not value:
        message = "An explicit endpoint URL is required"
        raise ValueError(message)
    if value.startswith("env."):
        value = environment.get(value[4:], "")
    if not value or any(ord(character) <= MAX_SPACE_OR_CONTROL for character in value):
        message = "Unresolved or malformed endpoint URL"
        raise ValueError(message)
    parsed = urlsplit(value)
    if (
        parsed.scheme not in {"http", "https"}
        or parsed.username is not None
        or parsed.password is not None
        or parsed.fragment
    ):
        message = "Endpoint must be HTTP(S), without userinfo or fragment"
        raise ValueError(message)
    host = _external_host(parsed.hostname or "")
    port = (
        parsed.port
        if parsed.port is not None
        else (443 if parsed.scheme == "https" else 80)
    )
    if not 1 <= port <= MAX_PORT:
        message = "Invalid endpoint port"
        raise ValueError(message)
    return host, port


def _key_destinations(
    name: str,
    key: Mapping[str, Any],
    environment: Mapping[str, str],
) -> Iterable[tuple[str, int]]:
    """
    Collect destinations for an enabled key.

    Yields
    ------
    Host-port pairs for Azure settings and model aliases.
    """
    if name == "azure":
        yield endpoint(key.get("azure_key_config", {}).get("endpoint"), environment)
        if not key.get("value"):
            yield "login.microsoftonline.com", 443
    for alias_name, alias in key.get("aliases", {}).items():
        if (
            isinstance(alias, dict)
            and alias.get("endpoint")
            and (alias_name in key["models"] or "*" in key["models"])
        ):
            yield endpoint(alias["endpoint"], environment)


def _provider_destinations(
    name: str,
    provider: Mapping[str, Any],
    environment: Mapping[str, str],
) -> Iterable[tuple[str, int]]:
    """
    Collect destinations for a provider with at least one usable key.

    Yields
    ------
    Host-port pairs for the provider and its keys.

    Raises
    ------
    ValueError
        If a non-Azure provider has no explicit base URL.
    """
    if provider.get("enabled") is False:
        return
    keys = [
        key
        for key in provider.get("keys", [])
        if key.get("enabled") is not False and key.get("models")
    ]
    if not keys:
        return
    base = provider.get("network_config", {}).get("base_url")
    if name != "azure" and not base:
        message = f"Provider {name} needs an explicit network_config.base_url for egress policy"
        raise ValueError(message)
    if base:
        yield endpoint(base, environment)
    for key in keys:
        yield from _key_destinations(name, key, environment)


def allowed_destinations(
    config: Mapping[str, Any], environment: Mapping[str, str]
) -> set[tuple[str, int]]:
    """
    Collect egress destinations from enabled providers and MCP clients.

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

    Examples
    --------
    >>> allowed_destinations({}, {})
    set()
    """
    destinations: set[tuple[str, int]] = set()
    for name, provider in config.get("providers", {}).items():
        destinations.update(_provider_destinations(name, provider, environment))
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


def render_squid_config(destinations: Iterable[tuple[str, int]]) -> str:
    r"""
    Render a default-deny Squid forward-proxy configuration.

    Parameters
    ----------
    destinations
        Canonical hostname-port pairs to allow through the forward proxy.

    Returns
    -------
    configuration
        Squid configuration text with deterministically ordered destination
        rules and a trailing newline.

    Raises
    ------
    ValueError
        If a destination is invalid or is not in canonical form.

    Examples
    --------
    >>> render_squid_config([]).endswith("http_access deny all\n")
    True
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
        f"acl podman_host dst {PODMAN_HOST_GATEWAY}",
        "acl forbidden_addresses dst 0.0.0.0/8 127.0.0.0/8 169.254.0.0/16 ::1/128 fe80::/10",
    ]
    pairs = []
    for index, (host, port) in enumerate(sorted(destinations)):
        if endpoint(f"https://{host}:{port}", {}) != (host, port):
            message = "Noncanonical policy destination"
            raise ValueError(message)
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
                "http_access deny forbidden_addresses !podman_host",
                "http_access allow configured_destination",
            ]
        )
    lines.append("http_access deny all")
    return "\n".join(lines) + "\n"


def main() -> None:
    """
    Write the egress policy and optionally replace this process with Squid.

    Notes
    -----
    Command-line arguments select the input configuration and output path.
    With ``--check``, write the policy without launching Squid.

    Examples
    --------
    .. code-block:: console

       $ python policy.py --check --config config.json --output squid.conf
    """
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", type=Path, default=Path("/etc/bifrost/config.json"))
    parser.add_argument("--output", type=Path, default=Path("/run/egress/squid.conf"))
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    destinations = allowed_destinations(json.loads(args.config.read_text()), os.environ)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(render_squid_config(destinations))
    if not args.check:
        # The image controls PATH; only an operator can set the config path.
        os.execvp("squid", ["squid", "-N", "-f", str(args.output)])  # ruff: ignore[start-process-with-no-shell, start-process-with-partial-path]


if __name__ == "__main__":
    try:
        main()
    except PermissionError:
        sys.stderr.write(
            "Egress configuration must be readable by Squid's fixed UID/GID 13:13.\n",
        )
        sys.exit(1)
    except (OSError, ValueError, TypeError, KeyError):
        sys.stderr.write(
            "Egress policy rejected: check configured endpoint URLs "
            "and environment references.\n",
        )
        sys.exit(1)
