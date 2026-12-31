{forHosts}:
forHosts "all" ({
  homeContribution,
  pkgs,
  hasPackage,
  ...
}: {
  # This test tests gnupg package selection to ensure the shell can invoke GPG with its configured
  # terminal.
  testInstallsGnupgForPrimaryUser = {
    expr = hasPackage pkgs.gnupg (homeContribution.home.packages or []);
    expected = true;
  };
})
