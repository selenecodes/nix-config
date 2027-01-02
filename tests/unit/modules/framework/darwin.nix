{
  lib,
  self,
  nativeHosts,
  includeSystemEvaluation,
}:
lib.optionalAttrs includeSystemEvaluation (lib.mapAttrs (_: host: {
  testSystemEvaluates = {
    expr = builtins.isString host.system.drvPath;
    expected = true;
  };
}) (nativeHosts self.darwinConfigurations))
