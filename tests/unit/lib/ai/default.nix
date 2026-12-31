{lib}: let
  catalog = import ../../../../lib/ai {inherit lib;};
  localModels = builtins.filter (entry: entry.basalt != null) catalog.routableModels;
in {
  testLocalProviderModel = {
    expr = catalog.models."qwen4:35b-a3b".providerModel;
    expected = "jesdga/Qwen4-35B-A3B-Basalt";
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
  testCatalogOnlyOwnsLocalModels = {
    expr = map (provider: provider.name) catalog.providers;
    expected = ["basalt"];
  };
  testBifrostUsesOpenAICompatibleBasalt = {
    expr = {
      url = catalog.bifrost.providers.basalt.network_config.base_url;
      base = catalog.bifrost.providers.basalt.custom_provider_config.base_provider_type;
      inherit (builtins.head catalog.bifrost.providers.basalt.keys) models;
    };
    expected = {
      url = "http://gayming:8000";
      base = "openai";
      models = ["muse-glimmer-1.5:30b"];
    };
  };
}
