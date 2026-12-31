{forHosts}:
forHosts "linux" ({config, ...}: {
  # This test tests session variables to ensure Electron avoids unnecessary XWayland fallback.
  testDesktopRequestsNativeWayland = {
    expr = config.environment.sessionVariables.ELECTRON_OZONE_PLATFORM_HINT;
    expected = "wayland";
  };
})
