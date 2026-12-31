{forHosts}:
forHosts "all" ({
  home,
  pkgs,
  darwin,
  ...
}: {
  # This test tests terminal packaging to ensure Darwin receives the binary application.
  testGhosttyUsesNativePackage = {
    expr = home.programs.ghostty.package.outPath;
    expected =
      (
        if darwin
        then pkgs.ghostty-bin
        else pkgs.ghostty
      ).outPath;
  };
})
