{forHosts}:
forHosts "darwin" ({hasCask, ...}: {
  # This test tests soundsource cask selection to ensure activation retains the desktop application.
  testHomebrewInstallsSoundsource = {
    expr = hasCask "soundsource";
    expected = true;
  };
})
