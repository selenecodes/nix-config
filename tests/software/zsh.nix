{
  forHosts,
  lib,
}:
forHosts "all" ({
    host,
    darwin,
    ...
  }:
    {
      # This test tests Zsh initialization order to ensure compinit sees packaged definitions
      # before fzf-tab binds keys.
      testZshLoadsPackagedCompletionsInOrder = {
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
    }
    // lib.optionalAttrs darwin {
      # This test tests system shell activation to ensure Darwin accepts the configured login
      # shell.
      testZshEnabled = {
        expr = host.config.programs.zsh.enable;
        expected = true;
      };
    })
