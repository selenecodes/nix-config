{forHosts}:
forHosts "all" ({
  config,
  homeContribution,
  hasPackage,
  ...
}: {
  # This test tests pyrefly package selection to ensure type checks use the stable Python toolchain.
  testInstallsPyreflyForPrimaryUser = {
    expr = hasPackage config.home-manager.extraSpecialArgs.pkgsStable.pyrefly (homeContribution.home.packages or []);
    expected = true;
  };
})
