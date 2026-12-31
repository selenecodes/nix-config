{
  forHosts,
  lib,
  includeSystemEvaluation,
}:
forHosts "darwin" ({host, ...}:
    {
      # This test tests Darwin package selection to ensure the host uses its intended package set.
      testDarwinSelectsNativePlatform = {
        expr = host.pkgs.stdenv.hostPlatform.system;
        expected = "aarch64-darwin";
      };
    }
    // lib.optionalAttrs includeSystemEvaluation {
      # This test tests the macOS system closure to ensure the native activation derivation can be
      # instantiated.
      testDarwinBuildDerivationEvaluates = {
        expr = builtins.isString host.system.drvPath;
        expected = true;
      };
    })
