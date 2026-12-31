{forHosts}:
forHosts "linux" ({
  config,
  pkgs,
  hasPackage,
  ...
}: {
  # This test tests wget package selection to ensure system users can download files.
  testInstallsWgetForSystemUsers = {
    expr = hasPackage pkgs.wget config.environment.systemPackages;
    expected = true;
  };
})
