{forHosts}:
forHosts "all" ({home, ...}: {
  # This test tests bat activation to ensure the pager supports syntax highlighting.
  testHomeManagerEnablesBat = {
    expr = home.programs.bat.enable;
    expected = true;
  };
})
