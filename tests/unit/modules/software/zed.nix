{
  lib,
  self,
  nativeHosts,
}: let
  testsForHost = host: let
    inherit (host.config.home-manager.users.selene) programs;
  in {
    # This test tests the editors that Home Manager manages on every host to ensure only one graphical
    # editor is installed and configured.
    testZedIsEnabledAndVscodeIsDisabled = {
      expr = programs.zed-editor.enable && !programs.vscode.enable;
      expected = true;
    };
  };
in {
  nixos = lib.mapAttrs (_: host:
    {
      # This test tests the Zed package of each NixOS host to ensure Home Manager installs Zed itself,
      # because there is no Homebrew on these hosts.
      testNixosHostsInstallZedFromNix = {
        expr = host.config.home-manager.users.selene.programs.zed-editor.package != null;
        expected = true;
      };
    }
    // testsForHost host) (nativeHosts self.nixosConfigurations);
  darwin = lib.mapAttrs (_: host:
    {
      # This test tests the Homebrew casks and the Zed package of each nix-darwin host to ensure Zed
      # is installed once, through Homebrew, while Home Manager only manages its settings.
      testDarwinHostsInstallZedFromHomebrew = {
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
