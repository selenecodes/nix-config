{forHosts}:
forHosts "all" ({
  name,
  config,
  pkgs,
  hasPackage,
  ...
}: {
  # This test tests slack package selection to ensure the work client stays off the gaming desktop.
  testInstallsSlackOnlyOnWorkHosts = {
    expr = hasPackage pkgs.slack config.environment.systemPackages;
    expected = name != "gayming";
  };
})
