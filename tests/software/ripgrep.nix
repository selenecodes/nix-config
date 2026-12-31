{forHosts}:
forHosts "all" ({home, ...}: {
  # This test tests ripgrep activation to ensure editor searches have a managed search binary.
  testHomeManagerEnablesRipgrep = {
    expr = home.programs.ripgrep.enable;
    expected = true;
  };
})
