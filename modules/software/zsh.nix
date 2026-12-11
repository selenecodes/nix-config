_: {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module.programs.zsh = {
          enable = true;
          # oh-my-zsh already runs compinit; skip the second run from /etc/zshrc.
          enableGlobalCompInit = false;
        };
      };
      darwin = {
        targets = ["*"];
        module.programs.zsh = {
          enable = true;
          # oh-my-zsh already runs compinit; skip the second run from /etc/zshrc.
          enableGlobalCompInit = false;
        };
      };
      homeManager = {
        targets = ["*"];
        module = {
          lib,
          pkgs,
          ...
        }: {
          home.sessionPath =
            lib.optionals pkgs.stdenv.hostPlatform.isDarwin [
              "/opt/homebrew/opt/libpq/bin"
            ]
            ++ ["$HOME/.local/bin"];

          programs.zsh = {
            enable = true;
            enableCompletion = true;
            defaultKeymap = "emacs";

            autosuggestion.enable = true;
            syntaxHighlighting.enable = true;
            localVariables.HISTDUP = "erase";

            oh-my-zsh = {
              enable = true;
              plugins = [
                "git"
                "sudo"
                "kubectl"
                "kubectx"
                "command-not-found"
                "docker"
                "docker-compose"
              ];
            };

            history = {
              append = true;
              extended = true;
              findNoDups = true;
              ignoreAllDups = true;
              ignoreDups = true;
              ignoreSpace = true;
              path = "$HOME/.zsh_history";
              save = 5000;
              saveNoDups = true;
              share = true;
              size = 5000;
            };

            shellAliases = {
              ls =
                if pkgs.stdenv.hostPlatform.isLinux
                then "eza"
                else "ls --color";
              vim = "nvim";
              c = "clear";
              composelint = "npx dclint --fix";
            };

            initContent = lib.mkMerge [
              # Register the packaged functions before completion initialization.
              (lib.mkOrder 550 ''
                fpath+=(${pkgs.zsh-completions}/share/zsh/site-functions)
              '')
              # Home Manager's fzf integration also binds Tab and runs at 910.
              (lib.mkOrder 920 ''
                source ${pkgs.zsh-fzf-tab}/share/fzf-tab/fzf-tab.plugin.zsh
              '')
              ''
                zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'
                zstyle ':completion:*' list-colors "''${(s.:.)LS_COLORS}"
                zstyle ':completion:*' menu no
                zstyle ':fzf-tab:complete:cd:*' fzf-preview 'ls --color $realpath'
                zstyle ':fzf-tab:complete:__zoxide_z:*' fzf-preview 'ls --color $realpath'
              ''
            ];
          };
        };
      };
    }
  ];
}
