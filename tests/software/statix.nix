{forHosts}:
forHosts "all" ({
  homeContribution,
  pkgs,
  hasPackage,
  ...
}: {
  # This test tests statix package selection to ensure the lint recipe can check Nix expressions.
  testInstallsStatixForPrimaryUser = {
    expr = hasPackage pkgs.statix (homeContribution.home.packages or []);
    expected = true;
  };
})
