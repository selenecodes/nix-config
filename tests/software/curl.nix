{forHosts}:
forHosts "linux" ({
  config,
  pkgs,
  hasPackage,
  ...
}: {
  # This test tests curl package selection to ensure system scripts can issue HTTP requests.
  testInstallsCurlForSystemUsers = {
    expr = hasPackage pkgs.curl config.environment.systemPackages;
    expected = true;
  };
})
