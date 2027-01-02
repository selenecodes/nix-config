{
  lib,
  self,
  nativeHosts,
  includeSystemEvaluation,
}:
lib.optionalAttrs includeSystemEvaluation (lib.mapAttrs (_: host: {
  # This test tests the complete system of each nix-darwin host to ensure its modules work together
  # and all its assertions pass.
  testDarwinSystemEvaluatesToDerivation = {
    expr = builtins.isString host.system.drvPath;
    expected = true;
  };
}) (nativeHosts self.darwinConfigurations))
