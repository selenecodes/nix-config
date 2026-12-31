{
  forHosts,
  lib,
}:
forHosts "all" ({
    home,
    darwin,
    config,
    pkgs,
    hasPackage,
    ...
  }:
    {
      # This test tests signing identity to ensure Git uses the hardware-backed public key.
      testGitUsesYubikeySigningIdentity = {
        expr = home.programs.git.signing.key;
        expected = "~/.ssh/id_git_signing.pub";
      };
    }
    // lib.optionalAttrs (!darwin) {
      # This test tests hardware token setup to ensure users have both device access and management
      # tools.
      testYubikeyIncludesUdevRulesAndManager = {
        expr = hasPackage pkgs.yubikey-personalization config.services.udev.packages && hasPackage pkgs.yubikey-manager config.environment.systemPackages;
        expected = true;
      };
    })
