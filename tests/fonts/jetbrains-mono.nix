{forHosts}:
forHosts "all" ({
  config,
  pkgs,
  hasPackage,
  ...
}: {
  # This test tests system font selection to ensure terminal prompt glyphs render on both platforms.
  testHostsInstallPatchedJetBrainsMono = {
    expr = hasPackage pkgs.nerd-fonts.jetbrains-mono config.fonts.packages;
    expected = true;
  };
})
