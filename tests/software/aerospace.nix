{forHosts}:
forHosts "darwin" ({home, ...}: {
  # This test tests window manager activation to ensure launchd restores tiling on login.
  testAerospaceStartsAtLogin = {
    expr = home.programs.aerospace.launchd.enable;
    expected = true;
  };
})
