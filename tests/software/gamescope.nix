{forHosts}:
forHosts ["gayming"] ({config, ...}: {
  # This test tests compositor privileges to ensure games can request elevated scheduling priority.
  testGamescopeCanAdjustScheduling = {
    expr = config.programs.gamescope.enable && config.programs.gamescope.capSysNice;
    expected = true;
  };
})
