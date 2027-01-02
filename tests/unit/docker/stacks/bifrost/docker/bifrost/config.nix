{lib}: let
  composeConfig = lib.importJSON ../../../../../../../docker/stacks/bifrost/docker/bifrost/config.json;
in {
  # This test tests the Azure alias of gpt-6-sol to ensure requests go to the right deployment and use
  # the European model name.
  testAzureSolAliasMapsToDeploymentAndEuropeanModelName = {
    expr = (builtins.head composeConfig.providers.azure.keys).aliases."gpt-6-sol";
    expected = {
      model_id = "gpt-6-sol";
      model_name = "eu/gpt-6-sol";
    };
  };
  # This test tests the routing rules of the gateway to ensure subagents use the local model first and
  # still work when it is not available.
  testSubagentRoutePrefersBasaltAndFallsBackToLuna = {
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
  # This test tests the models of the first Azure key to ensure the gateway offers every deployed
  # model and no model that is not deployed.
  testAzureKeyOffersExactlyTheWerkwijzeModels = {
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
  # This test tests the Azure alias of Microsoft-Decision-1 to ensure the gateway uses the deployment
  # name, which differs from the model name.
  testAzureDecisionModelAliasMapsToDeployment = {
    expr = (builtins.head composeConfig.providers.azure.keys).aliases."Microsoft-Decision-1";
    expected = "msft-decision-1";
  };
  # This test tests the Azure alias of text-embedding-3-large to ensure embeddings go to the right
  # deployment and use the European model name.
  testAzureEmbeddingAliasMapsToDeploymentAndEuropeanModelName = {
    expr = (builtins.head composeConfig.providers.azure.keys).aliases."text-embedding-3-large";
    expected = {
      model_id = "text-embedding-3-large";
      model_name = "eu/text-embedding-3-large";
    };
  };
  # This test tests the Azure proxy type and the Azure and GitLab addresses to ensure traffic to Azure
  # follows the proxy from the environment and both services use their intended address.
  testAzureAndGitlabUseExpectedProxyAndEndpoints = {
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
