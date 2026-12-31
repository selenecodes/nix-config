{
  lib,
  self,
  nativeHosts,
}: let
  testsForHost = host: let
    inherit (host.config.home-manager.users.selene) programs;
  in {
    testNeovimRemainsDefaultEditor = {
      expr = programs.neovim.defaultEditor && !programs.zed-editor.defaultEditor;
      expected = true;
    };
  };
in {
  nixos = lib.mapAttrs (_: testsForHost) (nativeHosts self.nixosConfigurations);
  darwin = lib.mapAttrs (_: testsForHost) (nativeHosts self.darwinConfigurations);
}
