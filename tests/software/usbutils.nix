{forHosts}:
forHosts "linux" ({
  config,
  pkgs,
  hasPackage,
  ...
}: {
  # This test tests usbutils package selection to ensure USB peripherals can be diagnosed before
  # login.
  testInstallsUsbutilsForSystemUsers = {
    expr = hasPackage pkgs.usbutils config.environment.systemPackages;
    expected = true;
  };
})
