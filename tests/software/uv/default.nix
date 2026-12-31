{forHosts}:
forHosts "all" ({home, ...}: {
  # This test tests interpreter selection to ensure project installs avoid system Python.
  testUvUsesOnlyManagedPython = {
    expr = home.programs.uv.settings.python-preference;
    expected = "only-managed";
  };
})
