{
  lib,
  self,
  nativeHosts,
}: let
  testsForHost = host: let
    inherit (host.config.home-manager.users.selene) programs;
  in {
    testZedReplacesVscode = {
      expr = programs.zed-editor.enable && !programs.vscode.enable;
      expected = true;
    };
  };
in {
  nixos = lib.mapAttrs (_: host:
    {
      testZedUsesNixPackage = {
        expr = host.config.home-manager.users.selene.programs.zed-editor.package != null;
        expected = true;
      };
    }
    // testsForHost host) (nativeHosts self.nixosConfigurations);
  darwin = lib.mapAttrs (_: host:
    {
      testStudioInstallsZedCask = {
        expr = {
          cask = lib.any (cask: cask.name == "zed") host.config.homebrew.casks;
          noNixPackage = host.config.home-manager.users.selene.programs.zed-editor.package == null;
        };
        expected = {
          cask = true;
          noNixPackage = true;
        };
      };
    }
    // testsForHost host) (nativeHosts self.darwinConfigurations);
}
