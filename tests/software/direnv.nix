{forHosts}:
forHosts "linux" ({home, ...}: {
  # This test tests direnv shell integration to ensure interactive Zsh sessions load the managed
  # hook.
  testDirenvIntegratesWithZsh = {
    expr = home.programs.direnv.enable && home.programs.direnv.enableZshIntegration;
    expected = true;
  };
})
