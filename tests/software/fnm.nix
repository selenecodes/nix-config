{forHosts}:
forHosts "all" ({
  config,
  homeContribution,
  hasPackage,
  ...
}: {
  # This test tests fnm package selection to ensure shell initialization can resolve fnm.
  testInstallsFnmForPrimaryUser = {
    expr = hasPackage config.home-manager.extraSpecialArgs.pkgsStable.fnm (homeContribution.home.packages or []);
    expected = true;
  };
})
