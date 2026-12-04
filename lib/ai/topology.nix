let
  basaltHost = "gayming";
  basaltPort = 8000;
  basaltUrl = "http://${basaltHost}:${toString basaltPort}";
in {
  bifrost = rec {
    url = "http://127.0.0.1:4000";
    baseUrl = "${url}/v1";
    mcpUrl = "${url}/mcp";
  };

  basalt = {
    host = basaltHost;
    port = basaltPort;
    url = basaltUrl;
    baseUrl = "${basaltUrl}/v1";
  };
}
