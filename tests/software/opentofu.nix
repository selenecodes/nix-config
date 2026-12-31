{forHosts}:
forHosts "all" ({
  name,
  homeContribution,
  pkgs,
  hasPackage,
  ...
}: {
  # This test tests opentofu package selection to ensure work projects can plan infrastructure
  # changes.
  testInstallsOpentofuOnlyOnWorkHosts = {
    expr = hasPackage pkgs.opentofu (homeContribution.home.packages or []);
    expected = name != "gayming";
  };
})
