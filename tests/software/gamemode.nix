{forHosts}:
forHosts ["gayming"] ({config, ...}: {
  # This test tests daemon ordering to ensure gamemoded does not start before session D-Bus.
  testGamemodeWaitsForGraphicalSession = {
    expr = config.systemd.user.services.gamemoded.wantedBy;
    expected = ["graphical-session.target"];
  };
})
