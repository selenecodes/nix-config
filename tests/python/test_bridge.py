"""Exercise GitLab forwarding with real MCP frames and in-memory transports."""

import logging
import os
import runpy
from collections.abc import AsyncGenerator
from contextlib import asynccontextmanager
from types import ModuleType
from unittest.mock import AsyncMock, Mock

import anyio
import pytest
from anyio.streams.memory import MemoryObjectReceiveStream, MemoryObjectSendStream
from conftest import STACK
from mcp.shared.message import ClientMessageMetadata, SessionMessage
from mcp_types import JSONRPCNotification, JSONRPCRequest, JSONRPCResponse

type TestTransport = tuple[
    MemoryObjectReceiveStream[SessionMessage | Exception],
    MemoryObjectSendStream[SessionMessage],
]


# This test tests the MCP handshake to ensure initialization keeps its original protocol
# version.
@pytest.mark.anyio
async def test_bridge_stamps_frames_only_after_initialize(
    gitlab: ModuleType, monkeypatch: pytest.MonkeyPatch
) -> None:
    """Forward initialize transparently and stamp only subsequent client frames."""
    local_send, local_read = anyio.create_memory_object_stream[
        SessionMessage | Exception
    ](0)
    local_write, local_receive = anyio.create_memory_object_stream[SessionMessage](0)
    remote_send, remote_read = anyio.create_memory_object_stream[
        SessionMessage | Exception
    ](0)
    remote_write, remote_receive = anyio.create_memory_object_stream[SessionMessage](0)
    received: list[SessionMessage] = []
    unrelated_id = 99

    @asynccontextmanager
    async def remote_transport(
        url: str, http_client: object
    ) -> AsyncGenerator[TestTransport]:
        assert url == "https://gitlab.example/mcp"
        assert http_client is client
        yield remote_read, remote_write

    @asynccontextmanager
    async def local_transport() -> AsyncGenerator[TestTransport]:
        yield local_read, local_write

    async def server() -> None:
        received.append(await remote_receive.receive())
        await remote_send.send(
            SessionMessage(JSONRPCResponse(jsonrpc="2.0", id=unrelated_id, result={}))
        )
        received.append(await remote_receive.receive())
        await remote_send.send(
            SessionMessage(
                JSONRPCResponse(
                    jsonrpc="2.0", id=1, result={"protocolVersion": "2025-11-25"}
                )
            )
        )
        received.append(await remote_receive.receive())
        await remote_send.send(
            SessionMessage(
                JSONRPCNotification(jsonrpc="2.0", method="notifications/message")
            )
        )
        await anyio.sleep_forever()

    async def caller() -> None:
        await local_send.send(
            SessionMessage(
                JSONRPCNotification(jsonrpc="2.0", method="notifications/early")
            )
        )
        unrelated = (await local_receive.receive()).message
        assert isinstance(unrelated, JSONRPCResponse)
        assert unrelated.id == unrelated_id
        await local_send.send(
            SessionMessage(JSONRPCRequest(jsonrpc="2.0", id=1, method="initialize"))
        )
        initialized = (await local_receive.receive()).message
        assert isinstance(initialized, JSONRPCResponse)
        assert initialized.result["protocolVersion"] == "2025-11-25"
        await local_send.send(
            SessionMessage(
                JSONRPCNotification(jsonrpc="2.0", method="notifications/initialized")
            )
        )
        notification = (await local_receive.receive()).message
        assert isinstance(notification, JSONRPCNotification)
        assert notification.method == "notifications/message"
        await local_send.aclose()

    monkeypatch.setattr(gitlab, "streamable_http_client", remote_transport)
    monkeypatch.setattr(gitlab, "stdio_server", local_transport)
    client = object()
    with anyio.fail_after(5):
        async with anyio.create_task_group() as tasks:
            tasks.start_soon(server)
            tasks.start_soon(caller)
            await gitlab.bridge(client, "https://gitlab.example/mcp")
            tasks.cancel_scope.cancel()
    assert received[0].metadata is None
    assert received[1].metadata is None
    metadata = received[2].metadata
    assert isinstance(metadata, ClientMessageMetadata)
    assert metadata.headers == {"mcp-protocol-version": "2025-11-25"}


# This test tests transport shutdown to ensure a disconnected peer cannot leave a task
# running.
@pytest.mark.anyio
@pytest.mark.parametrize("direction", ["upstream", "downstream", "remote-close"])
async def test_transport_termination_cancels_both_tasks(
    gitlab: ModuleType, monkeypatch: pytest.MonkeyPatch, direction: str
) -> None:
    """Cancel both tasks when a transport ends or reports an error frame."""
    local_send, local_read = anyio.create_memory_object_stream[
        SessionMessage | Exception
    ](1)
    remote_send, remote_read = anyio.create_memory_object_stream[
        SessionMessage | Exception
    ](1)
    write, _ = anyio.create_memory_object_stream[SessionMessage](1)

    @asynccontextmanager
    async def remote_transport(
        _url: str, **_kwargs: object
    ) -> AsyncGenerator[TestTransport]:
        yield remote_read, write

    @asynccontextmanager
    async def local_transport() -> AsyncGenerator[TestTransport]:
        yield local_read, write

    monkeypatch.setattr(gitlab, "streamable_http_client", remote_transport)
    monkeypatch.setattr(gitlab, "stdio_server", local_transport)
    if direction == "remote-close":
        await remote_send.aclose()
        with anyio.fail_after(5):
            await gitlab.bridge(object(), "https://gitlab.example/mcp")
    else:
        sender = local_send if direction == "upstream" else remote_send
        await sender.send(ValueError("synthetic transport error"))
        with (
            anyio.fail_after(5),
            pytest.RaisesGroup(
                pytest.RaisesExc(ValueError, match="synthetic transport error"),
            ),
        ):
            await gitlab.bridge(object(), "https://gitlab.example/mcp")


# This test tests the TLS context to ensure the bridge presents its certificate to
# GitLab.
def test_tls_context_loads_client_certificate(
    gitlab: ModuleType, monkeypatch: pytest.MonkeyPatch
) -> None:
    """Load the client PEM into a truststore-backed TLS client context."""
    context = Mock()
    constructor = Mock(return_value=context)
    monkeypatch.setattr(gitlab.truststore, "SSLContext", constructor)
    assert gitlab.tls_context("synthetic.pem") is context
    constructor.assert_called_once_with(gitlab.ssl.PROTOCOL_TLS_CLIENT)
    context.load_cert_chain.assert_called_once_with("synthetic.pem")


# This test tests missing credentials to ensure startup cannot proceed without both
# credentials.
@pytest.mark.anyio
@pytest.mark.parametrize("missing", ["token", "cert"])
async def test_bridge_rejects_missing_credentials(
    gitlab: ModuleType, monkeypatch: pytest.MonkeyPatch, missing: str
) -> None:
    """Reject missing credentials and remove the PAT from the process environment."""
    monkeypatch.setenv("GITLAB_PAT", "" if missing == "token" else "synthetic-token")
    monkeypatch.setenv("GITLAB_CLIENT_CERT", "")
    with pytest.raises(ValueError, match=r"GITLAB_PAT|GITLAB_CLIENT_CERT"):
        await gitlab.main()
    assert "GITLAB_PAT" not in os.environ


# This test tests HTTP authentication to ensure only the HTTP client receives the bearer
# token.
@pytest.mark.anyio
async def test_http_client_receives_mtls_and_bearer_token(
    gitlab: ModuleType, monkeypatch: pytest.MonkeyPatch
) -> None:
    """Pass mTLS and the bearer token only to the HTTP client."""
    monkeypatch.setenv("GITLAB_PAT", "synthetic-token")
    monkeypatch.setenv("GITLAB_CLIENT_CERT", "synthetic.pem")
    tls = Mock(return_value=object())
    client = AsyncMock()
    client.__aenter__.return_value = client
    constructor = Mock(return_value=client)
    forward = AsyncMock()
    monkeypatch.setattr(gitlab, "tls_context", tls)
    monkeypatch.setattr(gitlab.httpx2, "AsyncClient", constructor)
    monkeypatch.setattr(gitlab, "bridge", forward)
    await gitlab.main()
    tls.assert_called_once_with("synthetic.pem")
    assert constructor.call_args.kwargs["verify"] is tls.return_value
    assert constructor.call_args.kwargs["headers"] == {
        "Authorization": "Bearer synthetic-token"
    }
    forward.assert_awaited_once_with(client, "https://gitlab.at.rws.nl/api/v4/mcp")
    assert "GITLAB_PAT" not in os.environ


# This test tests bridge CLI diagnostics to ensure remote errors cannot leak secrets
# into logs.
def test_bridge_cli_redacts_errors(
    monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    """Suppress tokens and remote bodies from process-boundary error messages."""
    run = Mock(side_effect=RuntimeError("synthetic-secret"))
    monkeypatch.setattr(anyio, "run", run)
    monkeypatch.setattr(logging, "basicConfig", Mock())
    with pytest.raises(SystemExit, match="1"):
        runpy.run_path(str(STACK / "docker/gitlab-mcp/bridge.py"), run_name="__main__")
    assert "synthetic-secret" not in capsys.readouterr().err
