{gayming}: {
  # Both options open ports to every network.
  testSteamOpensNoPorts = {
    expr = {
      remotePlay = gayming.config.programs.steam.remotePlay.openFirewall;
      dedicatedServer = gayming.config.programs.steam.dedicatedServer.openFirewall;
    };
    expected = {
      remotePlay = false;
      dedicatedServer = false;
    };
  };
}
