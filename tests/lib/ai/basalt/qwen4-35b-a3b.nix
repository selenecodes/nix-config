{lib}: let
  ai = import ../../../../lib/ai/lib.nix {inherit lib;};
  model = import ../../../../lib/ai/basalt/qwen4-35b-a3b.nix {inherit (ai) mkAiModel;};
in {
  # This test tests Qwen token limits to ensure clients reserve a supported response budget.
  testQwenPublishesContextAndOutputLimits = {
    expr = model.limits;
    expected = {
      context = 262144;
      output = 131072;
    };
  };
}
