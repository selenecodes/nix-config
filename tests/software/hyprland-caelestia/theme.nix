{forHosts}:
forHosts "linux" ({host, ...}: {
  # This test tests Caelestia editor settings to ensure the launcher opens Zed without installing
  # VS Code extensions.
  testCaelestiaUsesZedEditor = {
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
})
