{
  forHosts,
  lib,
  includeSystemEvaluation,
}:
forHosts "linux" ({host, ...}:
    {
      # This test tests Linux package selection to ensure the host uses its intended package set.
      testNixosSelectsNativePlatform = {
        expr = host.pkgs.stdenv.hostPlatform.system;
        expected = "x86_64-linux";
      };
    }
    // lib.optionalAttrs includeSystemEvaluation {
      # This test tests the NixOS system closure to ensure the native activation derivation can be
      # instantiated.
      testNixosBuildDerivationEvaluates = {
        expr = builtins.isString host.config.system.build.toplevel.drvPath;
        expected = true;
      };
    })
