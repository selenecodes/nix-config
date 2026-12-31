{forHosts}:
forHosts "all" ({
  homeContribution,
  pkgs,
  hasPackage,
  ...
}: {
  # This test tests alejandra package selection to ensure the formatter used by just is on PATH.
  testInstallsAlejandraForPrimaryUser = {
    expr = hasPackage pkgs.alejandra (homeContribution.home.packages or []);
    expected = true;
  };
})
