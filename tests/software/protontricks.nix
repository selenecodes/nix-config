{forHosts}:
forHosts "linux" ({
  name,
  config,
  pkgs,
  hasPackage,
  ...
}: {
  # This test tests protontricks package selection to ensure gaming prefixes can be maintained.
  testInstallsProtontricksOnlyOnGayming = {
    expr = hasPackage pkgs.protontricks config.environment.systemPackages;
    expected = name == "gayming";
  };
})
