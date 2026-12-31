{forHosts}:
forHosts "darwin" ({hasCask, ...}: {
  # This test tests raycast cask selection to ensure activation retains the desktop application.
  testHomebrewInstallsRaycast = {
    expr = hasCask "raycast";
    expected = true;
  };
})
