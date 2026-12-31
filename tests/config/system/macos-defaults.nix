{forHosts}:
forHosts "darwin" ({config, ...}: {
  # This test tests Dock defaults to ensure recent apps stay out of the persistent launcher.
  testDockHidesRecentApplications = {
    expr = config.system.defaults.dock.show-recents;
    expected = false;
  };
})
