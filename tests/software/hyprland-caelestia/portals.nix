{forHosts}:
forHosts "linux" ({config, ...}: {
  # This test tests portal ordering to ensure unsupported requests can fall back to GTK.
  testHyprlandPrefersNativePortalWithGtkFallback = {
    expr = config.xdg.portal.config.hyprland.default;
    expected = "hyprland;gtk";
  };
})
