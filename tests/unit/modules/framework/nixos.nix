{
  lib,
  self,
  nativeHosts,
  includeSystemEvaluation,
}:
lib.optionalAttrs includeSystemEvaluation (lib.mapAttrs (_: host: {
  # This test tests the complete system of each NixOS host to ensure its modules work together and all
  # its assertions pass.
  testNixosSystemEvaluatesToDerivation = {
    expr = builtins.isString host.config.system.build.toplevel.drvPath;
    expected = true;
  };
}) (nativeHosts self.nixosConfigurations))
