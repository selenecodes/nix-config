let
  systemPackages = pkgs: [pkgs.git-credential-manager];
  rwsSslConfig = {
    sslCert = "~/certs/gitlab-at-rws-nl/git-rws-nl-mtls.pem";
  };
in
  _: {
    repository.features = [
      {
        nixos = {
          targets = ["*"];
          module = {pkgs, ...}: {
            environment.systemPackages = systemPackages pkgs;
          };
        };
        darwin = {
          targets = ["*"];
          module = {pkgs, ...}: {
            environment.systemPackages = systemPackages pkgs;
            homebrew.casks = ["git-credential-manager"];
          };
        };
        homeManager = {
          targets = ["*"];
          module = {
            lib,
            config,
            pkgs,
            ...
          }: {
            options.myConfig.git.signing = {
              key = lib.mkOption {
                example = "~/.ssh/id_ed25519.pub";
                description = "SSH public key or key file for Git signing. Setting this enables automatic signing. Leave null to omit the signing configuration.";
                relatedPackages = ["git"];
                type = lib.types.nullOr lib.types.str;
                default = null;
              };
              sshSignProgram = lib.mkOption {
                example = "/usr/bin/ssh-keygen";
                description = "SSH signing executable used when a signing key is set. Null leaves the signer to Git.";
                relatedPackages = ["openssh"];
                type = lib.types.nullOr lib.types.str;
                default = null;
              };
            };

            config.programs = {
              # Syntax-highlighted pager for git diff, log -p and show.
              delta = {
                enable = true;
                enableGitIntegration = true;
              };

              # Render lazygit's diffs with delta too.
              lazygit = {
                enable = true;
                settings.git.diffRenderers = [
                  {command = "${lib.getExe config.programs.delta.package} --{{colorScheme}} --paging=never";}
                ];
              };

              git = {
                enable = true;
                lfs.enable = true;
                ignores = ["CLAUDE.local.md" ".claude"];
                includes = [
                  {
                    condition = "gitdir:~/Documents/code/rws/";
                    contents = {
                      user = {
                        email = "selene.blok@rws.nl";
                      };
                    };
                  }
                ];
                settings = {
                  user.email = "selene.blok@gmail.com";
                  user.name = "Selene Blok";
                  push.autosetupremote = true;
                  init.defaultbranch = "main";
                  # List recently committed branches first in `git branch`.
                  branch.sort = "-committerdate";
                  # Drop origin/* refs for branches deleted on the remote.
                  fetch.prune = true;
                  # Stash uncommitted changes around a rebase instead of refusing.
                  rebase.autoStash = true;
                  # Show the common ancestor in conflict markers.
                  merge.conflictstyle = "zdiff3";
                  # Align diffs on distinctive lines rather than braces and blanks.
                  diff.algorithm = "histogram";
                  credential.helper = "manager";
                  credential.credentialStore =
                    if pkgs.stdenv.hostPlatform.isDarwin
                    then "keychain"
                    else if pkgs.stdenv.hostPlatform.isLinux
                    then "secretservice"
                    else null;
                  http."https://gitlab.at.rws.nl" = rwsSslConfig;
                  http."https://git.rws.nl" = rwsSslConfig;
                };
                signing = lib.mkIf (config.myConfig.git.signing.key != null) {
                  format = "ssh";
                  signByDefault = true;
                  key = config.myConfig.git.signing.key;
                  signer =
                    lib.mkIf (config.myConfig.git.signing.sshSignProgram != null)
                    config.myConfig.git.signing.sshSignProgram;
                };
              };
            };
          };
        };
      }
    ];
  }
