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
          }: let
            # Enroll separate Git credentials via docs/security/enrollment.md.
            # Enter algorithm and public data only. Rebuild from a reviewed
            # bootstrap commit before relying on the installed verifier.
            enableHardware = false;
            activeSlot = "primary";
            signingKeys = {}; # primary, spare and optionally recovery
            revoked = [];
            keys = builtins.attrValues signingKeys;
            ready =
              lib.elem activeSlot ["primary" "spare" "recovery"]
              && builtins.hasAttr activeSlot signingKeys
              && lib.length (lib.unique keys) >= 2
              && lib.all (
                key:
                  builtins.match "sk-ssh-ed25519@openssh[.]com [A-Za-z0-9+/]+=*" key != null
                  && !(lib.elem key revoked)
              ) keys;
            hardware =
              assert lib.assertMsg (!enableHardware || ready) "Enroll two approved Git security keys"; enableHardware;
            signers = pkgs.writeText "deployment-signers" (
              lib.concatMapStrings (key: "nix-deploy namespaces=\"git\" ${key}\n") keys
            );
            deploy = pkgs.writeShellApplication {
              name = "nix-verified-switch";
              runtimeInputs = [pkgs.git pkgs.openssh pkgs.coreutils pkgs.nh];
              text = ''
                if [[ $# != 2 || ! $1 =~ ^[a-zA-Z0-9_-]+$ || ! $2 =~ ^[0-9a-f]{40}$ ]]; then
                  echo "usage: nix-verified-switch HOST FULL_COMMIT_SHA" >&2
                  exit 2
                fi
                host=$1
                revision=$2
                work=$(mktemp -d)
                trap 'rm -rf -- "$work"' EXIT
                (
                  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_NO_REPLACE_OBJECTS=1
                  git clone --no-local --no-checkout -- "$PWD" "$work/release"
                  cd "$work/release"
                  [[ $(git cat-file -t "$revision") == commit ]] || exit 1
                  git -c gpg.program=false -c gpg.x509.program=false \
                    -c gpg.ssh.program=${pkgs.openssh}/bin/ssh-keygen \
                    -c gpg.ssh.allowedSignersFile=${signers} \
                    -c gpg.minTrustLevel=fully verify-commit "$revision" || exit 1
                  git checkout --detach "$revision" || exit 1
                )
                nh ${if pkgs.stdenv.hostPlatform.isDarwin then "darwin" else "os"} switch "$work/release" --hostname "$host" --ask
              '';
            };
          in {
            config.home.packages = lib.optional hardware deploy;
            options.myConfig.git.signing = {
              key = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
              };
              sshSignProgram = lib.mkOption {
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
                  gpg.ssh.allowedSignersFile = lib.mkIf hardware (toString signers);
                  tag.gpgSign = lib.mkIf hardware true;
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
                signing = lib.mkIf (hardware || config.myConfig.git.signing.key != null) {
                  format = "ssh";
                  signByDefault = true;
                  key =
                    if hardware
                    then "${config.home.homeDirectory}/.ssh/nix-hardware/git-${activeSlot}"
                    else config.myConfig.git.signing.key;
                  signer =
                    if hardware
                    then "${pkgs.openssh}/bin/ssh-keygen"
                    else lib.mkIf (config.myConfig.git.signing.sshSignProgram != null) config.myConfig.git.signing.sshSignProgram;
                };
              };
            };
          };
        };
      }
    ];
  }
