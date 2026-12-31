{forHosts}:
forHosts "darwin" ({
  config,
  pkgs,
  hasPackage,
  ...
}: {
  # This test tests betterdisplay package selection to ensure Studio can manage external monitors.
  testInstallsBetterdisplayForSystemUsers = {
    expr = hasPackage pkgs.betterdisplay config.environment.systemPackages;
    expected = true;
  };
})
