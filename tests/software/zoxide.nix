{forHosts}:
forHosts "all" ({home, ...}: {
  # This test tests zoxide shell integration to ensure interactive Zsh sessions load the managed
  # hook.
  testZoxideIntegratesWithZsh = {
    expr = home.programs.zoxide.enable && home.programs.zoxide.enableZshIntegration;
    expected = true;
  };
})
