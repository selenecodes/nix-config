{lib}: let
  catalog = import ../../../lib/ai {inherit lib;};
  localModels = builtins.filter (entry: entry.basalt != null) catalog.routableModels;
in {
  # This test tests Qwen provider identity to ensure rollback resolves the intended upstream
  # weights.
  testQwenMapsToBasaltRepository = {
    expr = catalog.models."qwen4:35b-a3b".providerModel;
    expected = "jesdga/Qwen4-35B-A3B-Basalt";
  };
  # This test tests active weight selection to ensure new inference requests use the selected
  # release.
  testActiveLocalModelIsMuse = {
    expr = catalog.basalt.activeModel.providerModel;
    expected = "jesdga/Muse-Glimmer-1.5-Basalt";
  };
  # This test tests the Muse context window to ensure clients can budget long prompts accurately.
  testMuseServingContextIs1M = {
    expr = catalog.basalt.activeModel.limits.context;
    expected = 1048576;
  };
  # This test tests Qwen registration to ensure switching back retains the architecture hint.
  testQwenStaysRegisteredForRollback = {
    expr = catalog.models."qwen4:35b-a3b".basalt.architecture;
    expected = "qwen4exp";
  };
  # This test tests local route count to ensure clients do not route to unloaded weights.
  testSingleLocalModel = {
    expr = builtins.length localModels;
    expected = 1;
  };
  # This test tests local route identity to ensure the published route points to the running
  # model.
  testLocalModelIsActive = {
    expr = (builtins.head localModels).name;
    expected = catalog.basalt.activeModel.name;
  };
  # This test tests catalog ownership to ensure Azure routing remains owned by the gateway JSON.
  testCatalogOnlyOwnsLocalModels = {
    expr = map (provider: provider.name) catalog.providers;
    expected = ["basalt"];
  };
}
