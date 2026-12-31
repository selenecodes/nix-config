{forHosts}:
forHosts "linux" ({
  config,
  pkgs,
  hasPackage,
  ...
}: {
  # This test tests hardware token setup to ensure users have both device access and management
  # tools.
  testYubikeyIncludesUdevRulesAndManager = {
    expr = hasPackage pkgs.yubikey-personalization config.services.udev.packages && hasPackage pkgs.yubikey-manager config.environment.systemPackages;
    expected = true;
  };
})
