{forHosts}:
forHosts "darwin" ({config, ...}: {
  # This test tests Homebrew activation to ensure removed casks leave no stale preferences.
  testHomebrewRemovesObsoleteCasks = {
    expr = config.homebrew.onActivation.cleanup;
    expected = "zap";
  };
})
