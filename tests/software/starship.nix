{forHosts}:
forHosts "all" ({home, ...}: {
  # This test tests starship shell integration to ensure interactive Zsh sessions load the managed
  # hook.
  testStarshipIntegratesWithZsh = {
    expr = home.programs.starship.enable && home.programs.starship.enableZshIntegration;
    expected = true;
  };
})
