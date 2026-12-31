{forHosts}:
forHosts "all" ({home, ...}: {
  # This test tests eza activation to ensure directory aliases resolve to the managed program.
  testHomeManagerEnablesEza = {
    expr = home.programs.eza.enable;
    expected = true;
  };
})
