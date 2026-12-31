{forHosts}:
forHosts "all" ({home, ...}: {
  # This test tests comma activation to ensure uninstalled commands can use the shared index.
  testHomeManagerEnablesNixIndexDatabaseComma = {
    expr = home.programs.nix-index-database.comma.enable;
    expected = true;
  };
})
