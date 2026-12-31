{forHosts}:
forHosts "all" ({
  config,
  homeContribution,
  hasPackage,
  ...
}: {
  # This test tests azure-cli package selection to ensure workload authentication uses the stable
  # CLI.
  testInstallsAzureCliForPrimaryUser = {
    expr = hasPackage config.home-manager.extraSpecialArgs.pkgsStable.azure-cli (homeContribution.home.packages or []);
    expected = true;
  };
})
