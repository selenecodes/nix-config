{forHosts}:
forHosts "all" ({
  config,
  pkgs,
  hasPackage,
  ...
}: {
  # This test tests signal package selection to ensure the desktop has an encrypted messaging
  # client.
  testInstallsSignalForSystemUsers = {
    expr = hasPackage pkgs.signal-desktop config.environment.systemPackages;
    expected = true;
  };
})
