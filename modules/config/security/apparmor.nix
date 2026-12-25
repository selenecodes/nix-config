# AppArmor: keep chat and notes apps away from keys and passwords.
#
# The profiles allow everything except a short list of paths and calls. That stops an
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
            signal = "${pkgs.signal-desktop}/bin/signal-desktop";
            slack = "${pkgs.slack}/bin/slack";
          };

          privatePaths = [
            # ====================================
            # Keys and password stores
            # ====================================
            "@{HOME}/.ssh/{,**}"
            "@{HOME}/.gnupg/{,**}"
            "@{HOME}/.config/sops/{,**}"
            "@{HOME}/.local/share/keyrings/{,**}"
            "@{run}/secrets{,.d}/{,**}"

            # ====================================
            # Sign-ins of command-line tools
            # ====================================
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

            # ====================================
            # Sockets that use keys or start containers
            # ====================================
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
              abi <abi/4.0>,
              include <tunables/global>

              profile ${name} ${command} {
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
            enable = lib.mkEnableOption "AppArmor with profiles for desktop apps" // {default = true;};
            enforce = lib.mkOption {
              type = lib.types.listOf (lib.types.enum (lib.attrNames apps));
              default = [];
              example = ["slack"];
              description = "Apps that are blocked from private files. For the others, access is only logged.";
            };
          };

          config = lib.mkIf cfg.enable {
            # The app sandbox mounts folders when it starts, which an enforced profile blocks.
            assertions =
              map (name: {
                assertion = !(config.myConfig.security.appSandbox.${name}.enable or false);
                message = "Use either myConfig.security.apparmor.enforce or myConfig.security.appSandbox for ${name}, not both.";
              })
              cfg.enforce;

            security.apparmor = {
              # Load AppArmor in the kernel, next to Landlock, Yama and BPF. Needs a reboot.
              # See: https://docs.kernel.org/admin-guide/LSM/apparmor.html
              enable = true;
              # One profile per app.
              # See: https://gitlab.com/apparmor/apparmor/-/wikis/QuickProfileLanguage
              policies = lib.mapAttrs mkPolicy apps;
            };

            # Check the profiles during the build, so a mistake fails there and not at boot.
            # See: https://gitlab.com/apparmor/apparmor/-/blob/v5.0.2/parser/apparmor_parser.pod
            system.checks = [
              (pkgs.runCommand "apparmor-profiles-check" {} ''
                # The configuration for boot, but with files from the store instead of /etc.
                sed 's|^Include /etc/apparmor.d$|Include ${etc."apparmor.d".source}|' \
                  ${etc."apparmor/parser.conf".source} > parser.conf
                for name in ${lib.escapeShellArgs (lib.attrNames apps)}; do
                  ${pkgs.apparmor-parser}/bin/apparmor_parser --config-file parser.conf \
                    --skip-kernel-load ${etc."apparmor.d".source}/$name
                done
                touch $out
              '')
            ];
          };
        };
      };
    }
  ];
}
