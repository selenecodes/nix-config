# Which USB and Thunderbolt devices may connect, and firmware updates for the devices we have.
#
# See docs/usb-and-thunderbolt.md for how to turn USBGuard on, add a device and roll back.
_: {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module = {
          config,
          lib,
          pkgs,
          ...
        }: let
          cfg = config.myConfig.security.usbguard;
          inherit (config.services.usbguard) package;
          user = config.myConfig.user.name;

          # A typing error in `rules` fails the build instead of the running system.
          checkedRules =
            pkgs.runCommand "usbguard-rules" {
              inherit (cfg) rules;
              passAsFile = ["rules"];
            } ''
              ${package}/bin/usbguard-rule-parser --file "$rulesPath"
              cp "$rulesPath" "$out"
            '';
          ruleFile =
            if cfg.rulesFile != null
            then cfg.rulesFile
            else "${checkedRules}";

          # What the desktop user may ask the daemon: see devices, not allow them.
          userAccess = pkgs.writeText "usbguard-user-access" ''
            Devices=list,listen
            Exceptions=listen
          '';
        in {
          options.myConfig.security.usbguard = {
            enable = lib.mkEnableOption "USBGuard, which blocks newly connected USB devices that are not on this host's list";
            rules = lib.mkOption {
              type = lib.types.lines;
              default = "";
              example = ''allow hash "jEP/6WzviqdJ5VSeTUY8PatCNBKeaREvo2OqdplND/o="'';
              description = ''
                The allowed devices, from `just usb-rules --hash-only`. This repository is public, so
                never put serial numbers here. Use `rulesFile` for the full rules.
              '';
            };
            rulesFile = lib.mkOption {
              type = lib.types.nullOr lib.types.externalPath;
              default = null;
              example = lib.literalExpression "config.sops.secrets.usbguard-rules.path";
              description = "Path on the host to a file with the allowed devices, kept out of this repository and the Nix store.";
            };
          };

          config = lib.mkIf cfg.enable {
            assertions = [
              {
                # Without rules every device that is plugged in later would be blocked, keyboards too.
                assertion = cfg.rulesFile != null || lib.any (line: builtins.match "[[:space:]]*allow[[:space:]].*" line != null) (lib.splitString "\n" cfg.rules);
                message = "myConfig.security.usbguard needs the devices of this host in `rules` or `rulesFile`. Create them with `just usb-rules`.";
              }
              {
                assertion = cfg.rulesFile == null || cfg.rules == "";
                message = "Set only one of myConfig.security.usbguard.rules and myConfig.security.usbguard.rulesFile.";
              }
              {
                assertion = lib.length (builtins.split ''serial ("[^"]|[a-z-]* ?[{])'' cfg.rules) == 1;
                message = "myConfig.security.usbguard.rules contains a serial number, and this repository is public. Use `just usb-rules --hash-only`, or `rulesFile`.";
              }
            ];

            services.usbguard = {
              enable = true;

              # ====================================
              # Policy
              # ====================================
              # The only list of allowed devices. The daemon cannot change it: it is in the Nix
              # store, or a secret that the service sees as read-only.
              # See: https://github.com/USBGuard/usbguard/blob/main/doc/man/usbguard-rules.conf.5.adoc
              inherit ruleFile;
              # Read no other rules. The default folder can be changed while the system runs.
              # See: https://github.com/USBGuard/usbguard/blob/main/doc/man/usbguard-daemon.conf.5.adoc
              ruleFolder = pkgs.emptyDirectory;
              # Block devices that are not on the list. They stay visible, so root can allow one.
              # See: https://github.com/USBGuard/usbguard/blob/main/doc/man/usbguard-daemon.conf.5.adoc
              implicitPolicyTarget = "block";
              # Leave devices alone that are connected when the daemon starts, so a missing rule
              # does not switch off the keyboard or dock at boot. The cost is that a device that is
              # plugged in before boot is not checked. `allow` would be worse: it also allows
              # blocked devices again each time the daemon restarts.
              # See: https://github.com/USBGuard/usbguard/blob/main/doc/man/usbguard-daemon.conf.5.adoc
              presentDevicePolicy = "keep";

              # ====================================
              # Who can control the daemon
              # ====================================
              # Only root can allow a device. Otherwise any program that runs as the desktop user
              # could do it. The user can still see devices, see preStart below.
              # See: https://github.com/USBGuard/usbguard/blob/main/doc/man/usbguard-daemon.conf.5.adoc
              IPCAllowedUsers = ["root"];
            };

            systemd.services.usbguard = {
              # Give up after five failed starts in a minute, so `systemctl --failed` shows the problem.
              # With the default of ten seconds, a slow start retries forever.
              # See: https://github.com/systemd/systemd/blob/main/man/systemd.unit.xml
              startLimitIntervalSec = 60;
              startLimitBurst = 5;
              preStart = lib.mkBefore ''
                # Do not start with missing or broken rules. USB then works as if USBGuard was off.
                if ! grep -q '^[[:space:]]*allow[[:space:]]' ${lib.escapeShellArg ruleFile} \
                  || ! ${package}/bin/usbguard-rule-parser --file ${lib.escapeShellArg ruleFile} > /dev/null 2>&1; then
                  echo "No valid USB rules in "${lib.escapeShellArg ruleFile}", so USBGuard does not start" >&2
                  exit 1
                fi
                install -m 0600 ${userAccess} /var/lib/usbguard/IPCAccessControl.d/${user}
              '';
              # Allow new devices again after USBGuard is stopped or turned off. Without this, every
              # new device stays blocked until a reboot. USBGuard has RestoreControllerDeviceState
              # for this, but in 1.1.4 it does nothing. After a crash new devices stay blocked.
              # See: https://docs.kernel.org/usb/authorization.html
              postStop = ''
                if [ "$SERVICE_RESULT" = success ]; then
                  for controller in /sys/bus/usb/devices/usb*/authorized_default; do
                    echo 1 > "$controller" || true
                  done
                fi
              '';
            };

            # Show a notification when a device is connected or blocked.
            # See: https://github.com/Cropi/usbguard-notifier
            systemd.user.services.usbguard-notifier = {
              description = "USBGuard notifications";
              wantedBy = ["graphical-session.target"];
              partOf = ["graphical-session.target"];
              after = ["graphical-session.target"];
              serviceConfig = {
                ExecStart = "${lib.getExe' pkgs.usbguard-notifier "usbguard-notifier"} --wait";
                Restart = "on-failure";
                RestartSec = 5;
              };
            };
          };
        };
      };
    }
    {
      nixos = {
        # The laptop uses a Thunderbolt dock.
        targets = ["rwslaptop"];
        module = {
          # Approve Thunderbolt devices and remember them. This only adds approvals: USB and
          # screens on a dock already work without one, so the dock keeps working at boot and at
          # the login screen. If the laptop limits which memory devices can reach
          # (iommu_dma_protection is 1), new devices are approved automatically. If not, each new
          # device waits until you run `boltctl enroll`.
          # See: https://docs.kernel.org/admin-guide/thunderbolt.html
          services.hardware.bolt.enable = true;
        };
      };
    }
    {
      nixos = {
        targets = ["gayming"];
        module = {
          # List firmware updates with `just firmware`. Nothing installs automatically.
          # See: https://github.com/fwupd/fwupd
          services.fwupd.enable = true;
        };
      };
    }
  ];
}
