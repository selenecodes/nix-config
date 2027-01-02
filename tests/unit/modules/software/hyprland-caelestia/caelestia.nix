{
  lib,
  self,
  nativeHosts,
}:
lib.mapAttrs (_: host: {
  # This test tests the Caelestia editor settings and the Home Manager activation to ensure the shell
  # opens Zed, does not change its theme and does not install its VS Code extension.
  testCaelestiaLaunchesZedAndLeavesEditorThemesAlone = {
    expr = let
      home = host.config.home-manager.users.selene;
      caelestia = builtins.fromJSON home.xdg.configFile."caelestia/config.json".text;
    in {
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
}) (nativeHosts self.nixosConfigurations)
