{forHosts}:
forHosts "linux" ({config, ...}: {
  # This test tests session management to ensure systemd owns the graphical session.
  testHyprlandUsesUwsm = {
    expr = config.programs.hyprland.enable && config.programs.hyprland.withUWSM;
    expected = true;
  };
})
