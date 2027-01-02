{
  lib,
  self,
  nativeHosts,
}: let
  testsForHost = host: let
    inherit (host.config.home-manager.users.selene) programs;
  in {
    # This test tests the default editor settings of Neovim and Zed on every host to ensure programs
    # that open an editor in a terminal keep using Neovim.
    testNeovimIsDefaultEditorInsteadOfZed = {
      expr = programs.neovim.defaultEditor && !programs.zed-editor.defaultEditor;
      expected = true;
    };
  };
in {
  nixos = lib.mapAttrs (_: testsForHost) (nativeHosts self.nixosConfigurations);
  darwin = lib.mapAttrs (_: testsForHost) (nativeHosts self.darwinConfigurations);
}
