let
  basaltHost = "gayming";
  basaltPort = 8000;
  basaltUrl = "http://${basaltHost}:${toString basaltPort}";
in {
  # Every device at home has an address in this range.
  homeNetwork = "10.10.0.0/16";

  # Home LAN address for clients on other machines.
  gayming.address = "10.10.50.10";

  # Home LAN address that may open SSH connections to gayming.
  studio.address = "10.10.60.81";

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
