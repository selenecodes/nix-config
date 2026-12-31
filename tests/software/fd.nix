{forHosts}:
forHosts "all" ({home, ...}: {
  # This test tests fd activation to ensure file search is available in each account.
  testHomeManagerEnablesFd = {
    expr = home.programs.fd.enable;
    expected = true;
  };
})
