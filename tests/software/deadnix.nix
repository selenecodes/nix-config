{forHosts}:
forHosts "all" ({
  homeContribution,
  pkgs,
  hasPackage,
  ...
}: {
  # This test tests deadnix package selection to ensure unused bindings can be detected locally.
  testInstallsDeadnixForPrimaryUser = {
    expr = hasPackage pkgs.deadnix (homeContribution.home.packages or []);
    expected = true;
  };
})
