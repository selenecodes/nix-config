{forHosts}:
forHosts "linux" ({
  name,
  config,
  ...
}: {
  # This test tests Steam targeting to ensure the laptop avoids the gamescope session.
  testOnlyGamingDesktopStartsSteamSession = {
    expr = config.programs.steam.gamescopeSession.enable;
    expected = name == "gayming";
  };
  # This test tests Steam firewall defaults to ensure gaming services do not open inbound ports.
  testSteamKeepsRemotePlayAndServerPortsClosed = {
    expr = config.programs.steam.remotePlay.openFirewall || config.programs.steam.dedicatedServer.openFirewall;
    expected = false;
  };
})
