{
  lib,
  hosts,
}:
lib.mapAttrs (_: host: {
  # The prompt and Ghostty use the icons of the Nerd Fonts version.
  testHostsInstallFontJetBrainsMono = {
    expr = lib.elem host.pkgs.nerd-fonts.jetbrains-mono.outPath (map (font: font.outPath) host.config.fonts.packages);
    expected = true;
  };
})
hosts
