{forHosts}:
forHosts "all" ({home, ...}: {
  # This test tests fzf shell integration to ensure interactive Zsh sessions load the managed hook.
  testFzfIntegratesWithZsh = {
    expr = home.programs.fzf.enable && home.programs.fzf.enableZshIntegration;
    expected = true;
  };
})
