_: let
  topology = import ../../../lib/ai/topology.nix;
in {
  # This test tests gateway endpoints to ensure local clients never send API requests over the
  # LAN.
  testGatewayApisBindToLoopback = {
    expr = [topology.bifrost.baseUrl topology.bifrost.mcpUrl];
    expected = ["http://127.0.0.1:4000/v1" "http://127.0.0.1:4000/mcp"];
  };
}
