{lib}: let
  catalog = import ../lib/ai {inherit lib;};
  localModels = builtins.filter (entry: entry.vllm != null) catalog.routableModels;
  composeConfig = import ../lib/ai/bifrost-compose.nix {inherit lib;};
in {
  testAzureProviderModel = {
    expr = catalog.models."eu/gpt-6-sol".providerModel;
    expected = "gpt-6-sol";
  };
  testLocalProviderModel = {
    expr = catalog.models."qwen3.8:27b".providerModel;
    expected = "unsloth/Qwen3.8-27B-NVFP4";
  };
  testBifrostAzureAlias = {
    expr = (builtins.head catalog.bifrost.providers.azure.keys).aliases."eu/gpt-6-sol";
    expected = "gpt-6-sol";
  };
  testQwenServingContextUnchanged = {
    expr = catalog.vllm.activeModel.limits.context;
    expected = 131072;
  };
  testSingleLocalModel = {
    expr = builtins.length localModels;
    expected = 1;
  };
  testLocalModelIsActive = {
    expr = (builtins.head localModels).name;
    expected = catalog.vllm.activeModel.name;
  };
  testWerkwijzeAzureModels = {
    expr = (builtins.head composeConfig.providers.azure.keys).models;
    expected = [
      "gpt-6-astra"
      "gpt-6-luna"
      "gpt-6-sol"
      "gpt-6.1-sol"
      "gpt-6.1-terra"
      "text-embedding-3-large"
      "Microsoft-Decision-1"
    ];
  };
  testWerkwijzeDecisionAlias = {
    expr = (builtins.head composeConfig.providers.azure.keys).aliases."Microsoft-Decision-1".model_name;
    expected = "msft-decision-1";
  };
  testWerkwijzeNetworkPolicy = {
    expr = {
      proxy = composeConfig.providers.azure.proxy_config.type;
      endpoint = (builtins.head composeConfig.providers.azure.keys).azure_key_config.endpoint;
      gitlab = (builtins.elemAt composeConfig.mcp.client_configs 3).connection_string;
    };
    expected = {
      proxy = "environment";
      endpoint = "https://apim.datalab-01.azure.grid.rws.nl/";
      gitlab = "http://gitlab-mcp:8000/mcp";
    };
  };
}
