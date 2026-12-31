{lib}: let
  composeConfig = lib.importJSON ../../docker/stacks/bifrost/docker/bifrost/config.json;
in {
  # This test tests the Azure Sol alias to ensure billing uses the European model identifier.
  testAzureSolMapsToEuropeanDeployment = {
    expr = (builtins.head composeConfig.providers.azure.keys).aliases."gpt-6-sol";
    expected = {
      model_id = "gpt-6-sol";
      model_name = "eu/gpt-6-sol";
    };
  };
  # This test tests subagent failover to ensure local outages preserve a cloud fallback.
  testSubagentRoutePrefersBasaltWithLunaFallback = {
    expr = composeConfig.governance.routing_rules;
    expected = [
      {
        id = "subagent";
        name = "subagent";
        enabled = true;
        cel_expression = ''model == "subagent"'';
        targets = [
          {
            provider = "basalt";
            model = "muse-glimmer-1.5:30b";
            weight = 1.0;
          }
        ];
        fallbacks = ["azure/gpt-6-luna"];
        scope = "global";
        priority = 0;
      }
    ];
  };
  # This test tests Azure deployment selection to ensure unapproved deployments do not become
  # routable.
  testAzureExposesApprovedDeployments = {
    expr = (builtins.head composeConfig.providers.azure.keys).models;
    expected = [
      "gpt-6-astra"
      "gpt-6-luna"
      "gpt-6-sol"
      "gpt-6.1-sol"
      "gpt-6.1-terra"
      "gpt-6.2-sol"
      "gpt-6.2-astra"
      "Microsoft-Decision-1"
      "text-embedding-3-large"
    ];
  };
  # This test tests the Decision model alias to ensure pricing resolves the provider deployment
  # name.
  testAzureDecisionUsesPricingAlias = {
    expr = (builtins.head composeConfig.providers.azure.keys).aliases."Microsoft-Decision-1";
    expected = "msft-decision-1";
  };
  # This test tests embedding aliases to ensure embedding usage uses the expected regional rate.
  testEmbeddingDeploymentAndPricingAlias = {
    expr = (builtins.head composeConfig.providers.azure.keys).aliases."text-embedding-3-large";
    expected = {
      model_id = "text-embedding-3-large";
      model_name = "eu/text-embedding-3-large";
    };
  };
  # This test tests gateway network settings to ensure outbound traffic follows the gateway proxy
  # policy.
  testGatewayUsesProxyAndInternalGitlabBridge = {
    expr = {
      proxy = composeConfig.providers.azure.proxy_config.type;
      endpoint = (builtins.head composeConfig.providers.azure.keys).azure_key_config.endpoint;
      gitlab = (lib.findFirst (client: client.name == "gitlab") null composeConfig.mcp.client_configs).connection_string;
    };
    expected = {
      proxy = "environment";
      endpoint = "https://apim.datalab-01.azure.grid.rws.nl/";
      gitlab = "http://gitlab-mcp:8000/mcp";
    };
  };
}
