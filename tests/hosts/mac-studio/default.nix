{forHosts}:
forHosts "darwin" ({config, ...}: {
  # This test tests Intel compatibility to ensure Homebrew can install translated applications.
  testStudioEnablesRosettaForHomebrew = {
    expr = config.nix-homebrew.enable && config.nix-homebrew.enableRosetta;
    expected = true;
  };
})
