let
  basaltHost = "gayming";
  basaltPort = 8000;
  basaltUrl = "http://${basaltHost}:${toString basaltPort}";
in {
  # LAN address; compose.yml's egress-proxy extra_hosts must match (tests/basalt.nix).
  gayming.address = "10.10.50.10";

  bifrost = rec {
    url = "http://127.0.0.1:4000";
    baseUrl = "${url}/v1";
    mcpUrl = "${url}/mcp";
    # Context window Bifrost's /v1/models reports for the Azure models.
    azureContextLimit = 922000;
  };

  basalt = {
    host = basaltHost;
    port = basaltPort;
    url = basaltUrl;
    baseUrl = "${basaltUrl}/v1";
  };
}
