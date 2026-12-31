{forHosts}:
forHosts "all" ({
  config,
  home,
  pkgs,
  darwin,
  hasPackage,
  ...
}: {
  # This test tests browser provisioning to ensure Linux has a fallback for Chrome-only sites.
  testHostsEnableZenAndLinuxChrome = {
    expr = home.programs.zen-browser.enable && (darwin || hasPackage pkgs.google-chrome config.environment.systemPackages);
    expected = true;
  };
})
