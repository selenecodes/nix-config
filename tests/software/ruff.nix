{forHosts}:
forHosts "all" ({home, ...}: {
  # This test tests ruff activation to ensure Python formatting works in the user environment.
  testHomeManagerEnablesRuff = {
    expr = home.programs.ruff.enable;
    expected = true;
  };
})
