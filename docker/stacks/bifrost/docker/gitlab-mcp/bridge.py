"""Forward OpenCode's stdio MCP connection to GitLab over authenticated mTLS."""

import logging
import os
import ssl
import sys
from collections.abc import AsyncIterable, Awaitable, Callable

import anyio
import httpx2
import truststore
from mcp.client.streamable_http import streamable_http_client
from mcp.server.stdio import stdio_server
from mcp.shared.message import ClientMessageMetadata, SessionMessage
from mcp_types import JSONRPCRequest, JSONRPCResponse


async def _forward(
    stream: AsyncIterable[SessionMessage | Exception],
    send: Callable[[SessionMessage], Awaitable[None]],
    prepare: Callable[[SessionMessage], None],
    lifetime: anyio.CancelScope,
) -> None:
    """Forward prepared frames and end the bridge when one stream closes."""
    async for frame in stream:
        if isinstance(frame, Exception):
            raise frame
        prepare(frame)
        await send(frame)
    lifetime.cancel()


async def bridge(client: httpx2.AsyncClient, url: str) -> None:
    """
    Forward stdio messages to the MCP URL until either stream closes.

    Parameters
    ----------
    client
        HTTP client configured with the upstream credentials.
    url
        URL of the upstream MCP server.

    Examples
    --------
    >>> await bridge(client, "https://gitlab.example/mcp")  # doctest: +SKIP
    """
    # V2 transports expect the session layer to stamp the negotiated version.
    # This transparent bridge forwards initialize rather than creating a session.
    protocol_version = None
    initialize_id = None

    def stamp_request(frame: SessionMessage) -> None:
        nonlocal initialize_id
        message = frame.message
        if isinstance(message, JSONRPCRequest) and message.method == "initialize":
            initialize_id = message.id
        elif protocol_version:
            frame.metadata = ClientMessageMetadata(
                headers={"mcp-protocol-version": protocol_version},
            )

    def track_response(frame: SessionMessage) -> None:
        nonlocal protocol_version
        message = frame.message
        if isinstance(message, JSONRPCResponse) and message.id == initialize_id:
            protocol_version = message.result.get("protocolVersion")

    async with (
        anyio.create_task_group() as lifetime,
        streamable_http_client(url, http_client=client) as (remote_read, remote_write),
        stdio_server() as (local_read, local_write),
    ):
        lifetime.start_soon(
            _forward,
            local_read,
            remote_write.send,
            stamp_request,
            lifetime.cancel_scope,
        )
        lifetime.start_soon(
            _forward,
            remote_read,
            local_write.send,
            track_response,
            lifetime.cancel_scope,
        )
        await anyio.sleep_forever()


def tls_context(cert: str) -> truststore.SSLContext:
    """
    Create a TLS client context with the client certificate and system trust roots.

    Parameters
    ----------
    cert
        Path to the PEM bundle containing the client certificate and private key.

    Returns
    -------
    A TLS context ready for an authenticated HTTP client.

    Examples
    --------
    >>> context = tls_context("/run/certs/gitlab-client.pem")  # doctest: +SKIP
    """
    tls = truststore.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
    tls.load_cert_chain(cert)
    return tls


async def main() -> None:
    """
    Start the GitLab bridge with the provisioned token and certificate.

    Raises
    ------
    ValueError
        If either required credential is missing from the environment.

    Examples
    --------
    .. code-block:: console

       $ python gitlab-mcp-bridge.py
    """
    token = os.environ.pop("GITLAB_PAT", "")
    if not token:
        message = "GITLAB_PAT is required; launch with opencode_gitlab"
        raise ValueError(message)
    cert = os.environ.get("GITLAB_CLIENT_CERT", "")
    if not cert:
        message = (
            "GITLAB_CLIENT_CERT must point to a PEM certificate/private-key bundle"
        )
        raise ValueError(message)

    async with httpx2.AsyncClient(
        verify=tls_context(cert),
        headers={"Authorization": f"Bearer {token}"},
        timeout=httpx2.Timeout(30, read=300),
    ) as client:
        await bridge(client, "https://gitlab.at.rws.nl/api/v4/mcp")


if __name__ == "__main__":
    logging.basicConfig(level=logging.WARNING, stream=sys.stderr)
    try:
        anyio.run(main)
    except Exception:  # ruff: ignore[blind-except] -- Redact all transport errors.
        # Never dump HTTP headers, token values, or remote response bodies.
        sys.stderr.write(
            "GitLab MCP bridge failed; check the PAT, PEM bundle, VPN and TLS trust.\n",
        )
        sys.exit(1)
