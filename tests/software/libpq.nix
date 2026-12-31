{forHosts}:
forHosts "all" ({
  name,
  homeContribution,
  pkgs,
  hasPackage,
  ...
}: {
  # This test tests libpq package selection to ensure work projects have PostgreSQL client
  # libraries.
  testInstallsLibpqOnlyOnWorkHosts = {
    expr = hasPackage pkgs.libpq (homeContribution.home.packages or []);
    expected = name != "gayming";
  };
})
