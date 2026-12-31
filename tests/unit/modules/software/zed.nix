{
  lib,
  hosts,
  nixosHosts,
  darwinHosts,
}: let
  homeOf = host: host.config.home-manager.users.selene;
in {
  all =
    lib.mapAttrs (_: host: {
      testZedReplacesVscode = {
        expr = let
          inherit (homeOf host) programs;
        in
          programs.zed-editor.enable && !programs.vscode.enable;
        expected = true;
      };
    })
    hosts;
  nixos =
    lib.mapAttrs (_: host: {
      testZedUsesNixPackage = {
        expr = (homeOf host).programs.zed-editor.package != null;
        expected = true;
      };
    })
    nixosHosts;
  darwin =
    lib.mapAttrs (_: host: {
      testStudioInstallsZedCask = {
        expr = {
          cask = lib.any (cask: cask.name == "zed") host.config.homebrew.casks;
          noNixPackage = (homeOf host).programs.zed-editor.package == null;
        };
        expected = {
          cask = true;
          noNixPackage = true;
        };
      };
    })
    darwinHosts;
}
