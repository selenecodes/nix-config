{forHosts}:
forHosts "all" ({
  homeContribution,
  pkgs,
  hasPackage,
  ...
}: {
  # This test tests nixd package selection to ensure editors can start a Nix language server.
  testInstallsNixdForPrimaryUser = {
    expr = hasPackage pkgs.nixd (homeContribution.home.packages or []);
    expected = true;
  };
})
