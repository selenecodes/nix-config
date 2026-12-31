{forHosts}:
forHosts "all" ({host, ...}: let
  inherit (host.config.home-manager.users.selene) programs;
in {
  # This test tests editor precedence to ensure terminal commands avoid launching a graphical
  # editor.
  testNeovimRemainsDefaultEditor = {
    expr = programs.neovim.defaultEditor && !programs.zed-editor.defaultEditor;
    expected = true;
  };
})
