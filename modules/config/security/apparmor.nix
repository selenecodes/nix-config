# Desktop profiles and selected tools from apparmor.d.
#
# The desktop profiles allow everything except a short list of paths and calls. That stops an
# app, or a plugin inside it, that simply reads a key file. It does not stop an attacker
# who asks another program to read it, for example over D-Bus.
#
# Steam, browsers and containers get no profile and work as before. Docker only uses
# AppArmor when /sbin/apparmor_parser exists, and NixOS does not have that path.
_: {
  repository.features = [
    {
      nixos = {
        targets = ["gayming" "rwslaptop"];
        module = {
          config,
          lib,
          pkgs,
          ...
        }: let
          inherit (config.environment) etc;
          cfg = config.myConfig.security.apparmor;

          # The command that starts each app. Everything it starts gets the same limits.
          apps = {
            obsidian = "${pkgs.obsidian}/bin/obsidian";
            slack = "${pkgs.slack}/bin/slack";
          };

          collection = pkgs.callPackage ../../../lib/apparmor-d {};
          signalMode = cfg.profiles.signal-desktop;
          selected =
            lib.filterAttrs (_: mode: mode != "disable") cfg.profiles
            // lib.optionalAttrs (signalMode != "disable") {
              child-open-strict = signalMode;
              signal-desktop-chrome-sandbox = signalMode;
            };
          prepared =
            pkgs.runCommand "apparmor-d-selected" {
              nativeBuildInputs = [pkgs.apparmor-parser];
            } ''
              bash ${../../../lib/apparmor-d/select.sh} ${collection} ${lib.escapeShellArgs (lib.attrNames selected)}
            '';
          policies =
            lib.mapAttrs mkPolicy apps
            // lib.mapAttrs (name: state: {
              inherit state;
              path = "${prepared}/${name}";
            })
            selected;

          privatePaths = [
            # Keys and password stores
            "@{HOME}/.ssh/{,**}"
            "@{HOME}/.gnupg/{,**}"
            "@{HOME}/.config/sops/{,**}"
            "@{HOME}/.local/share/keyrings/{,**}"
            "@{run}/secrets{,.d}/{,**}"

            # Sign-ins of command-line tools
            "@{HOME}/.aws/{,**}"
            "@{HOME}/.azure/{,**}"
            "@{HOME}/.claude/.credentials.json"
            "@{HOME}/.codex/auth.json"
            "@{HOME}/.config/gh/{,**}"
            "@{HOME}/.docker/{,**}"
            "@{HOME}/.git-credentials"
            "@{HOME}/.kube/{,**}"
            "@{HOME}/.local/share/opencode/auth.json"
            "@{HOME}/.netrc"
            "@{HOME}/.terraform.d/{,**}"
            "@{run}/user/*/containers/auth.json"

            # Sockets that use keys or start containers
            "@{HOME}/.1password/agent.sock"
            "@{run}/user/*/gcr/ssh"
            "@{run}/user/*/gnupg/{,**}"
            "@{run}/user/*/keyring/{,.}ssh"
            "@{run}/docker.sock"
            "@{run}/podman/podman.sock"
            "@{run}/user/*/podman/podman.sock"
          ];

          mkPolicy = name: command: let
            enforced = lib.elem name cfg.enforce;
            # AppArmor also applies deny rules in complain mode. So only log until the app is enforced.
            # See: https://gitlab.com/apparmor/apparmor/-/blob/v5.0.2/parser/apparmor.d.pod
            limit =
              if enforced
              then "audit deny"
              else "audit";
          in {
            state =
              if enforced
              then "enforce"
              else "complain";
            profile = ''
              # Older versions do not check connections to sockets.
              abi <abi/5.0>,
              include <tunables/global>

              # Sockets of services with their own view of the filesystem, such as nscd, have an
              # incomplete path. Without this flag AppArmor blocks them, also in complain mode.
              profile ${name} ${command} flags=(attach_disconnected) {
                allow all,

                ${lib.concatMapStringsSep "\n  " (path: "${limit} ${path} rwkl,") privatePaths}

                # Renaming a folder above a private path, or mounting that path somewhere else,
                # would get around the paths above.
                ${limit} @{HOME}/{.1password,.claude,.codex,.config,.local,.local/share,.local/share/opencode}/ w,
                ${limit} mount,
                ${limit} pivot_root,

                # Other programs keep keys in their memory and environment.
                ${limit} ptrace (read, trace) peer=unconfined,
              }
            '';
          };
        in {
          options.myConfig.security.apparmor = {
            enable = lib.mkEnableOption "desktop and apparmor.d profiles" // {default = true;};
            profiles = lib.mkOption {
              type = lib.types.attrsOf (lib.types.enum ["complain" "enforce" "disable"]);
              default = {};
              description = "Modes by apparmor.d filename. Explicit deny rules also apply in complain mode.";
            };
            enforce = lib.mkOption {
              type = lib.types.listOf (lib.types.enum (lib.attrNames apps));
              default = [];
              example = ["slack"];
              description = "Apps that are blocked from private files. For the others, access is only logged.";
            };
          };

          # The Signal profile attaches to the app inside its Linux bundle.
          config = lib.mkMerge [
            {
              myConfig.security.apparmor.profiles = {
                findmnt = lib.mkDefault "complain";
                lsblk = lib.mkDefault "complain";
                signal-desktop = lib.mkDefault "complain";
                top = lib.mkDefault "complain";
              };
            }

            (lib.mkIf cfg.enable {
              # The app sandbox mounts folders when it starts, which an enforced profile blocks.
              assertions =
                [
                  {
                    assertion = lib.all (
                      name:
                        builtins.match "[a-zA-Z0-9][a-zA-Z0-9._+-]*" name
                        != null
                        && !(apps ? ${name})
                        && name != "signal"
                    ) (lib.attrNames selected);
                    message = "Use simple apparmor.d names, signal-desktop for Signal, and local policies for Obsidian and Slack.";
                  }
                  {
                    assertion = !(cfg.profiles ? child-open-strict || cfg.profiles ? signal-desktop-chrome-sandbox);
                    message = "Signal's two helper policies follow profiles.signal-desktop.";
                  }
                  {
                    assertion = signalMode != "enforce" || !(config.myConfig.security.appSandbox.signal.enable or false);
                    message = "Do not enforce Signal's profile together with the Signal app sandbox.";
                  }
                ]
                ++ map (name: {
                  assertion = !(config.myConfig.security.appSandbox.${name}.enable or false);
                  message = "Use either myConfig.security.apparmor.enforce or myConfig.security.appSandbox for ${name}, not both.";
                })
                cfg.enforce;

              security.apparmor = {
                # CIS already enables AppArmor. Standalone VM tests also need it.
                # See: https://docs.kernel.org/admin-guide/LSM/apparmor.html
                enable = true;
                # One profile per app.
                # See: https://gitlab.com/apparmor/apparmor/-/wikis/QuickProfileLanguage
                inherit policies;
              };

              # Check the profiles during the build, so a mistake fails there and not at boot.
              # See: https://gitlab.com/apparmor/apparmor/-/blob/v5.0.2/parser/apparmor_parser.pod
              system.checks = [
                (pkgs.runCommand "apparmor-profiles-check" {} ''
                  # The configuration for boot, but with files from the store instead of /etc.
                  sed 's|^Include /etc/apparmor.d$|Include ${etc."apparmor.d".source}|' \
                    ${etc."apparmor/parser.conf".source} > parser.conf
                  for name in ${lib.escapeShellArgs (lib.attrNames policies)}; do
                    ${pkgs.apparmor-parser}/bin/apparmor_parser --config-file parser.conf \
                      --skip-kernel-load ${etc."apparmor.d".source}/$name
                  done
                  touch $out
                '')
              ];
            })
          ];
        };
      };
    }
  ];
}
