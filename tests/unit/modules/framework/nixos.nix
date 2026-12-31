{
  lib,
  self,
  nativeHosts,
  includeSystemEvaluation,
}:
lib.optionalAttrs includeSystemEvaluation (lib.mapAttrs (_: host: {
  testSystemEvaluates = {
    expr = builtins.isString host.config.system.build.toplevel.drvPath;
    expected = true;
  };
}) (nativeHosts self.nixosConfigurations))
