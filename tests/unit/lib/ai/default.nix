{lib}: let
  catalog = import ../../../../lib/ai {inherit lib;};
  localModels = builtins.filter (entry: entry.basalt != null) catalog.routableModels;
in {
  # This test tests the provider model of the registered Qwen model to ensure a rollback downloads the
  # version that was made for Basalt.
  testQwenUsesItsBasaltModelRepository = {
    expr = catalog.models."qwen4:35b-a3b".providerModel;
    expected = "jesdga/Qwen4-35B-A3B-Basalt";
  };
  # This test tests which model is active in the Basalt catalog to ensure a change of the served model
  # is a deliberate choice.
  testActiveBasaltModelIsMuseGlimmer = {
    expr = catalog.basalt.activeModel.providerModel;
    expected = "jesdga/Muse-Glimmer-1.5-Basalt";
  };
  # This test tests the context limit of the active Basalt model to ensure clients and the server can
  # use the full context of 1,048,576 tokens.
  testActiveBasaltModelHasOneMillionTokenContext = {
    expr = catalog.basalt.activeModel.limits.context;
    expected = 1048576;
  };
  # This test tests the Basalt architecture of the inactive Qwen model to ensure it stays registered
  # with what is needed to switch back to it.
  testQwenKeepsItsBasaltArchitectureForRollback = {
    expr = catalog.models."qwen4:35b-a3b".basalt.architecture;
    expected = "qwen4exp";
  };
  # This test tests the number of Basalt models that can be routed to to ensure the gateway never
  # offers a local model that is not being served.
  testOnlyOneLocalModelIsRoutable = {
    expr = builtins.length localModels;
    expected = 1;
  };
  # This test tests the name of the first routable Basalt model to ensure requests for the local model
  # reach the model that is being served.
  testRoutableLocalModelIsTheActiveModel = {
    expr = (builtins.head localModels).name;
    expected = catalog.basalt.activeModel.name;
  };
  # This test tests the providers in the Nix catalog to ensure hosted providers are only defined in
  # the JSON configuration of the gateway.
  testCatalogContainsOnlyTheBasaltProvider = {
    expr = map (provider: provider.name) catalog.providers;
    expected = ["basalt"];
  };
  # This test tests the Basalt provider that is generated for Bifrost to ensure the gateway uses the
  # right address, protocol and model name.
  testBifrostReachesBasaltAsOpenaiCompatibleProvider = {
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
