{forHosts}:
forHosts "linux" ({
  config,
  pkgs,
  hasPackage,
  ...
}: {
  # This test tests pciutils package selection to ensure hardware diagnostics can enumerate PCI
  # devices.
  testInstallsPciutilsForSystemUsers = {
    expr = hasPackage pkgs.pciutils config.environment.systemPackages;
    expected = true;
  };
})
