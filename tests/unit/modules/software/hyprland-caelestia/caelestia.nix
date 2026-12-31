{
  lib,
  nixosHosts,
}:
lib.mapAttrs (_: host: let
  home = host.config.home-manager.users.selene;
  caelestia = builtins.fromJSON home.xdg.configFile."caelestia/config.json".text;
in {
  testCaelestiaUsesZedEditor = {
    expr = {
      launcher = caelestia.apps.editor == ["zeditor"];
      zedThemeDisabled = !caelestia.theme.targets.zed;
      noVscodeActivation = !(home.home.activation ? installCaelestiaVscodeExtension);
    };
    expected = {
      launcher = true;
      zedThemeDisabled = true;
      noVscodeActivation = true;
    };
  };
})
nixosHosts
