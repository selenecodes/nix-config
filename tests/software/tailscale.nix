{forHosts}:
forHosts "linux" ({
  name,
  config,
  ...
}: {
  # This test tests tailnet membership to ensure the work laptop stays outside the private network.
  testOnlyGamingDesktopEnablesTailscale = {
    expr = config.services.tailscale.enable;
    expected = name == "gayming";
  };
})
