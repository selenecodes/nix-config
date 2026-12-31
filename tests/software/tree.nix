{forHosts}:
forHosts "all" ({
  homeContribution,
  pkgs,
  hasPackage,
  ...
}: {
  # This test tests tree package selection to ensure users can inspect directory hierarchies.
  testInstallsTreeForPrimaryUser = {
    expr = hasPackage pkgs.tree (homeContribution.home.packages or []);
    expected = true;
  };
})
