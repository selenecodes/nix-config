{lib}: let
  ai = import ../../../../lib/ai/lib.nix {inherit lib;};
  model = import ../../../../lib/ai/basalt/muse-glimmer-1.5.nix {inherit (ai) mkAiModel;};
in {
  # This test tests Muse token limits to ensure clients reserve a supported response budget.
  testMusePublishesContextAndOutputLimits = {
    expr = model.limits;
    expected = {
      context = 1048576;
      output = 131072;
    };
  };
}
