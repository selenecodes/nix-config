{lib}: let
  adapter = (import ../../modules/framework/eval-modules.nix {inherit lib;})._module.args.evalModulesModule;
  evaluate = extra:
    (lib.evalModules {
      modules = [
        adapter
        {
          fn = args: {inherit (args) system modules;};
          args.system = "aarch64-darwin";
          module = {};
        }
        extra
      ];
    }).config.evaluation;
in {
  # This test tests evaluator arguments to ensure host selection survives module composition.
  testEvaluatorForwardsSystemAndOneComposedModule = {
    expr = let result = evaluate {}; in [result.system (builtins.length result.modules)];
    expected = ["aarch64-darwin" 1];
  };
  # This test tests conflicting evaluation results to ensure callers cannot replace derived state.
  testEvaluationRejectsSecondDefinition = {
    expr = (evaluate {evaluation = {};}).system;
    expectedError.msg = "read-only";
  };
}
