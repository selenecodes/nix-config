{
  forHosts,
  lib,
}:
forHosts "darwin" ({config, ...}: {
  # This test tests backup tools to ensure developer caches can be excluded from backups.
  testHomebrewInstallsAsimov = {
    expr = lib.any (brew: brew.name == "asimov") config.homebrew.brews;
    expected = true;
  };
})
