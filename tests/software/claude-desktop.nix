{
  forHosts,
  lib,
}:
forHosts "linux" ({config, ...}: {
  # This test tests Claude desktop packaging to ensure the Debian application is exposed in the
  # system profile.
  testLinuxInstallsClaudeDesktopBeta = {
    expr = lib.any (pkg: lib.getName pkg == "claude-desktop") config.environment.systemPackages;
    expected = true;
  };
})
