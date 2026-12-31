{forHosts}:
forHosts "all" ({
  homeContribution,
  pkgs,
  hasPackage,
  ...
}: {
  # This test tests just package selection to ensure repository recipes can run from a fresh login.
  testInstallsJustForPrimaryUser = {
    expr = hasPackage pkgs.just (homeContribution.home.packages or []);
    expected = true;
  };
})
