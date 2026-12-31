{
  lib,
  hosts,
}:
lib.mapAttrs (_: host: let
  inherit (host.config.home-manager.users.selene) programs;
in {
  testNeovimRemainsDefaultEditor = {
    expr = programs.neovim.defaultEditor && !programs.zed-editor.defaultEditor;
    expected = true;
  };
})
hosts
