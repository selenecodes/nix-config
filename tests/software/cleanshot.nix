{forHosts}:
forHosts "darwin" ({hasCask, ...}: {
  # This test tests cleanshot cask selection to ensure activation retains the desktop application.
  testHomebrewInstallsCleanshot = {
    expr = hasCask "cleanshot";
    expected = true;
  };
})
