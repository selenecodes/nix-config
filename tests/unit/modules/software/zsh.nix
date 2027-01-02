{
  lib,
  self,
  nativeHosts,
}: let
  shellTestsForHost = host: {
    # This test tests the order of the generated Zsh configuration and its key bindings to ensure
    # packaged completions are found, and fzf-tab is loaded after the completion system and fzf.
    testZshLoadsCompletionsAndPluginsInOrder = {
      expr = let
        inherit (host.config.home-manager.users.selene.programs.zsh) defaultKeymap initContent;
        parts = lib.splitString "source $ZSH/oh-my-zsh.sh" initContent;
        beforeCompinit = builtins.head parts;
        afterCompinit = lib.last parts;
        beforeFzfTab = builtins.head (lib.splitString "/share/fzf-tab/fzf-tab.plugin.zsh" afterCompinit);
        completionsPath = builtins.unsafeDiscardStringContext "${host.pkgs.zsh-completions}/share/zsh/site-functions";
      in
        defaultKeymap
        == "emacs"
        && lib.length parts == 2
        && lib.hasInfix completionsPath beforeCompinit
        && lib.hasInfix "/share/fzf/completion.zsh" beforeFzfTab
        && lib.hasInfix "/share/fzf-tab/fzf-tab.plugin.zsh" afterCompinit;
      expected = true;
    };
  };
in {
  nixos = lib.mapAttrs (_: shellTestsForHost) (nativeHosts self.nixosConfigurations);
  darwin = lib.mapAttrs (_: host:
    {
      # This test tests the Zsh option of each nix-darwin host to ensure the system prepares the
      # environment for the login shell.
      testZshIsEnabledOnDarwinHosts = {
        expr = host.config.programs.zsh.enable;
        expected = true;
      };
    }
    // shellTestsForHost host) (nativeHosts self.darwinConfigurations);
}
