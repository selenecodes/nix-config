{lib}: let
  catalog = import ../lib/ai {inherit lib;};
  localModels = builtins.filter (entry: entry.basalt != null) catalog.routableModels;
  composeConfig = lib.importJSON ../docker/stacks/bifrost/docker/bifrost/config.json;
in {
  testLocalProviderModel = {
    expr = catalog.models."qwen4:35b-a3b".providerModel;
    expected = "jesdga/Qwen4-35B-A3B-Basalt";
  };
  testBifrostAzureAlias = {
    expr = (builtins.head composeConfig.providers.azure.keys).aliases."gpt-6-sol";
    expected = {
      model_id = "gpt-6-sol";
      model_name = "eu/gpt-6-sol";
    };
  };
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
  testActiveLocalModelIsMuse = {
    expr = catalog.basalt.activeModel.providerModel;
    expected = "jesdga/Muse-Glimmer-1.5-Basalt";
  };
  testMuseServingContextIs1M = {
    expr = catalog.basalt.activeModel.limits.context;
    expected = 1048576;
  };
  testQwenStaysRegisteredForRollback = {
    expr = catalog.models."qwen4:35b-a3b".basalt.architecture;
    expected = "qwen4exp";
  };
  testSingleLocalModel = {
    expr = builtins.length localModels;
    expected = 1;
  };
  testLocalModelIsActive = {
    expr = (builtins.head localModels).name;
    expected = catalog.basalt.activeModel.name;
  };
  testWerkwijzeAzureModels = {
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
  testWerkwijzeDecisionAlias = {
    expr = (builtins.head composeConfig.providers.azure.keys).aliases."Microsoft-Decision-1";
    expected = "msft-decision-1";
  };
  testEmbeddingDeploymentAndPricingAlias = {
    expr = (builtins.head composeConfig.providers.azure.keys).aliases."text-embedding-3-large";
    expected = {
      model_id = "text-embedding-3-large";
      model_name = "eu/text-embedding-3-large";
    };
  };
  testCatalogOnlyOwnsLocalModels = {
    expr = map (provider: provider.name) catalog.providers;
    expected = ["basalt"];
  };
  testWerkwijzeNetworkPolicy = {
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
