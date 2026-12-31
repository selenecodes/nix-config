{forHosts}:
forHosts "all" ({home, ...}: {
  # This test tests opencode activation to ensure gateway models appear in the coding client.
  testHomeManagerEnablesOpencode = {
    expr = home.programs.opencode.enable;
    expected = true;
  };
})
