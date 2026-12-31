{
  forHosts,
  lib,
}:
forHosts "linux" ({host, ...}: {
  # This test tests Caelestia editor settings to ensure the launcher opens Zed without installing
  # VS Code extensions.
  testCaelestiaUsesZedEditor = {
    expr = let
      home = host.config.home-manager.users.selene;
    in {
      launcher = lib.hasInfix ''editor = "zeditor"'' home.xdg.configFile."caelestia/hypr-vars.lua".text;
      zedThemeDisabled = !home.programs.caelestia.cli.settings.theme.enableZed;
      noVscodeActivation = !(home.home.activation ? installCaelestiaVscodeExtension);
    };
    expected = {
      launcher = true;
      zedThemeDisabled = true;
      noVscodeActivation = true;
    };
  };
})
