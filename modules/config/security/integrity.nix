# File integrity: report files that changed behind Nix's back.
#
# Two checks, both read-only. They report, and never repair or block anything.
#   file-integrity  Daily. Looks at the files outside the Nix store that can start programs or
#                   grant access.
#   store-verify    Weekly. Checks that the files in the Nix store still match their recorded hash.
#
# A rebuild changes many of the watched files. `file-integrity` compares those with what Nix built
# and skips the ones that match, so most rebuilds report nothing. AIDE watches the rest: it compares
# them with a saved baseline. A rebuild that adds accounts or updates the boot loader is reported.
# After a change you made yourself, run `sudo file-integrity accept`. It shows every difference and
# asks before it saves a new baseline.
#
# This finds mistakes, damaged files and simple attacks. It cannot stop someone who is already root:
# they can change the baseline, the store database or these checks. The baseline is also only as clean
# as the machine was when it was made.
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
          cfg = config.myConfig.security.integrity;
          user = config.users.users.${config.myConfig.user.name};
          home = lib.replaceStrings ["."] ["\\\\."] user.home;
          stateDir = "/var/lib/file-integrity";
          # Other disks and subvolumes than /, which `find -xdev` does not enter by itself. On gayming / is in
          # memory, so nearly everything that stays is on these.
          otherDisks = lib.attrNames (lib.filterAttrs (path: fileSystem: !(lib.elem path ["/" "/nix"]) && lib.elem fileSystem.fsType ["btrfs" "ext4" "xfs"]) config.fileSystems);
          containerData = lib.concatMap (root: map (name: "${root}/var/lib/${name}") ["docker" "containerd" "containers"]) ["" "/persist"];
          wrapperNames = lib.mapAttrsToList (_: wrapper: wrapper.program) (lib.filterAttrs (_: wrapper: wrapper.enable) config.security.wrappers);

          fileIntegrity = pkgs.writeShellApplication {
            name = "file-integrity";
            runtimeInputs = with pkgs; [aide coreutils diffutils findutils gnugrep gnused jq];
            text = ''
              action=''${1:-}
              case "$action" in
                check | accept) ;;
                *) echo "usage: sudo file-integrity check|accept" >&2; exit 2 ;;
              esac
              if [[ $EUID != 0 ]]; then echo "file-integrity needs root" >&2; exit 2; fi

              state=${stateDir}
              umask 077
              mkdir -p "$state"
              work=$(mktemp -d -p "$state")
              trap 'rm -rf -- "$work"' EXIT

              # Read paths and write AIDE rules that match exactly those paths.
              # $1 comes before each path and $2 after it.
              rules_for() {
                sed -e 's/\\/\x01/g' -e 's/[].+*?(){}^$|[]/\\\\&/g' -e 's/[ @]/\\&/g' -e 's/%/%25/g' \
                  -e 's/\x01/\\\\\\\\/g' -e "s|.*|$1&\$$2|"
              }

              # The functions below print paths. The ones named after `unchanged` are left out of the
              # check, because they match what Nix built.

              # Print the files below $2 that are the same as what Nix built in $1.
              unchanged_files() {
                local tree=$1 root=$2 name path i
                local -a names=() live=() built=()
                mapfile -d "" names < <(find "$tree/" -mindepth 1 \( -type f -o -type l \) -printf '%P\0')
                mapfile -d "" live < <(printf "$root/%s\0" "''${names[@]}" | xargs -0 realpath -zm --)
                mapfile -d "" built < <(printf "$tree/%s\0" "''${names[@]}" | xargs -0 realpath -zm --)
                if [[ "''${#live[@]} ''${#built[@]}" != "''${#names[@]} ''${#names[@]}" ]]; then return; fi
                for i in "''${!names[@]}"; do
                  name=''${names[i]}
                  path=$root/$name
                  if [[ -L $path ]]; then
                    if [[ ''${live[i]} == "''${built[i]}" ]]; then echo "$path"; fi
                  # NixOS copies a file instead of linking it when the file has its own mode.
                  elif [[ -f $path && -O $path && -f $tree/$name.mode ]] \
                    && [[ $(stat -c %04a "$path") == "$(< "$tree/$name.mode")" ]] \
                    && cmp -s "$path" "$tree/$name"; then
                    echo "$path"
                  fi
                done
                # Folders that Nix made, unless someone else can write to them.
                while IFS= read -r -d "" name; do
                  path=$root/$name
                  if [[ ! -L $path && -n $(find "$path" -maxdepth 0 -type d -user "$(stat -c %u "$root")" ! -perm /022 2> /dev/null) ]]; then
                    echo "$path"
                  fi
                done < <(find "$tree/" -mindepth 1 -type d -printf '%P\0')
              }

              # Print the kernels, initrds and boot menu entries that belong to a system generation.
              unchanged_boot_files() {
                local generation kernel initrd options file entry
                local -A entries=()
                on_boot() { local path=''${1#/nix/store/}; echo "/EFI/nixos/''${path/\//-}.efi"; }
                for generation in /nix/var/nix/profiles/system-*-link; do
                  if [[ ! -e $generation/boot.json ]]; then continue; fi
                  { read -r kernel; read -r initrd; read -r options; } < <(
                    jq -r '."org.nixos.bootspec.v1" | .kernel, .initrd, (["init=" + .init] + .kernelParams | join(" "))' "$generation/boot.json"
                  ) || continue
                  kernel=$(realpath "$kernel")
                  initrd=$(realpath "$initrd")
                  for file in "$kernel" "$initrd"; do
                    if cmp -s "$file" "/boot$(on_boot "$file")"; then echo "/boot$(on_boot "$file")"; fi
                  done
                  entries["linux $(on_boot "$kernel")"$'\n'"initrd $(on_boot "$initrd")"$'\n'"options $options"]=1
                done
                for entry in /boot/loader/entries/nixos-*.conf; do
                  if [[ ! -f $entry ]]; then continue; fi
                  options=$(grep -vE '^(title|version|machine-id|sort-key) ' "$entry" || true)
                  if [[ -n $options && -v entries["$options"] ]]; then echo "$entry"; fi
                done
              }

              unchanged_link() { if [[ -L $1 && $(readlink "$1") == "$2" ]]; then echo "$1"; fi; }

              # Setuid programs run with the rights of their owner. NixOS only makes them in
              # /run/wrappers, which is emptied at every boot, so any other one deserves a look.
              # Container images are left out: only root can reach their files.
              setuid_files() {
                local path
                local -A wrappers=(${lib.concatMapStringsSep " " (name: "[${lib.escapeShellArg name}]=1") wrapperNames})
                while IFS= read -r -d "" path; do echo "$path"; done < <(
                  find ${lib.escapeShellArgs (["/"] ++ otherDisks)} -xdev \( ${lib.concatMapStringsSep " -o " (path: "-path ${path}") (["/nix"] ++ containerData)} \) -prune \
                    -o -type f -perm /6000 -uid -1000 -print0 2> /dev/null
                )
                for path in ${config.security.wrapperDir}/*; do
                  if [[ ! -v wrappers["''${path##*/}"] ]]; then realpath "$path"; fi
                done
              }

              {
                echo "database_in=file:$state/aide.db"
                echo "database_out=file:$work/aide.db"
                # Leave the hashes of the baseline itself out of the report, and say nothing without changes.
                echo "database_attrs=E"
                echo "report_quiet=yes"
                # First, because AIDE uses the first rule that matches.
                {
                  unchanged_files /run/current-system/etc /etc
                  unchanged_link /etc/static "$(realpath /run/current-system/etc)"
                  unchanged_files ${config.home-manager.users.${user.name}.home-files} ${lib.escapeShellArg user.home}
                  unchanged_boot_files
                  unchanged_link /bin/sh ${config.environment.binsh}
                  unchanged_link /usr/bin/env ${config.environment.usrbinenv}
                  ${lib.optionalString (config.environment.ldso != null) "unchanged_link /lib64/${baseNameOf pkgs.stdenv.cc.bintools.dynamicLinker} ${config.environment.ldso}"}
                } | rules_for "!" ""
                cat ${config.environment.etc."aide.conf".source}
                setuid_files | rules_for "" " Full"
              } > "$work/aide.conf"

              if [[ ! -e $state/aide.db ]]; then
                aide --config "$work/aide.conf" --init > /dev/null
                mv "$work/aide.db" "$state/aide.db"
                echo "There was no baseline, so a new one was made. This is normal once, after the first install."
                echo "At any other time, find out who removed ${stateDir}/aide.db."
                exit 1
              fi

              # For `accept`, the new baseline comes from the same scan as the report, so nothing in it
              # is unseen.
              mode=--check
              if [[ $action == accept ]]; then mode=--update; fi
              status=0
              aide --config "$work/aide.conf" "$mode" || status=$?
              # AIDE adds up 1 for new, 2 for removed and 4 for changed files. Higher is an error.
              if ((status > 7)); then exit "$status"; fi
              if ((status == 0)); then echo "No unexpected changes."; exit 0; fi

              if [[ $action == check ]]; then
                echo "If you made these changes yourself, run: sudo file-integrity accept"
                exit 1
              fi
              read -rp "Accept all of these changes as the new baseline? [y/N] " answer
              if [[ $answer != [yY] ]]; then echo "The baseline was not changed."; exit 1; fi
              mv "$work/aide.db" "$state/aide.db"
              echo "Saved the new baseline."
            '';
          };

          storeVerify = pkgs.writeShellApplication {
            name = "store-verify";
            runtimeInputs = [config.nix.package pkgs.coreutils pkgs.findutils pkgs.gnused];
            text = ''
              stamp=$STATE_DIRECTORY/last-success
              if [[ -n $(find "$stamp" -mtime -7 2> /dev/null) ]]; then exit 0; fi
              # Without the line that Nix prints for every path.
              if ! nix --offline store verify --all --no-trust 2>&1 | sed '/^checking /d'; then
                echo "To download a damaged path again: sudo nix store repair /nix/store/..."
                exit 1
              fi
              touch "$stamp"
              echo "Every store path matches its recorded hash."
            '';
          };

          alert = pkgs.writeShellApplication {
            name = "integrity-alert";
            runtimeInputs = [pkgs.coreutils pkgs.libnotify];
            text = ''
              bus=/run/user/$(id -u)/bus
              if [[ ! -S $bus ]]; then echo "Nobody is logged in, so there is no notification."; exit 0; fi
              export DBUS_SESSION_BUS_ADDRESS=unix:path=$bus
              notify-send --urgency=critical --app-name="Integrity check" "$1 needs attention" "Details: journalctl -u $1"
            '';
          };

          # Limits both checks share.
          sandbox = {
            Type = "oneshot";
            # Give way to games and other programs that want the processor.
            # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#CPUSchedulingPolicy=
            CPUSchedulingPolicy = "idle";
            # The same for the disk. Only some I/O schedulers use this, and NVMe disks often have none.
            # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#IOSchedulingClass=
            IOSchedulingClass = "idle";
            # The checks only write in their own folder.
            # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#ProtectSystem=
            ProtectSystem = "strict";
            # The checks need no network.
            # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#PrivateNetwork=
            PrivateNetwork = true;
            # Remove what a program that only reads files does not need.
            # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#Sandboxing
            LockPersonality = true;
            NoNewPrivileges = true;
            PrivateDevices = true;
            ProtectClock = true;
            ProtectControlGroups = true;
            ProtectHostname = true;
            ProtectKernelLogs = true;
            ProtectKernelModules = true;
            ProtectKernelTunables = true;
            RestrictRealtime = true;
            RestrictSUIDSGID = true;
            SystemCallArchitectures = "native";
          };
        in {
          options.myConfig.security.integrity = {
            files.enable = lib.mkOption {
              type = lib.types.bool;
              default = true;
              description = "Check once a day for changed files outside the Nix store that can start programs or grant access.";
            };
            files.ignore = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [];
              example = ["/home/selene/\\\\.local/bin/my-tool$"];
              description = "Paths the daily check leaves out, as AIDE patterns. See {manpage}`aide.conf(5)`.";
            };
            storeVerify.enable = lib.mkOption {
              type = lib.types.bool;
              default = true;
              description = "Check once a week that the files in the Nix store match their recorded hash.";
            };
          };

          config = lib.mkMerge [
            (lib.mkIf cfg.files.enable {
              environment.systemPackages = [fileIntegrity];

              # See: https://aide.github.io/doc/
              environment.etc."aide.conf".text = ''
                # ====================================
                # What to compare
                # ====================================
                # Type, mode, owner, link target, access lists, extended attributes and contents.
                # Not times or inode numbers: a rebuild writes files again without changing them.
                Full = ftype+p+u+g+l+acl+xattrs+sha256

                # ====================================
                # Left out: these change in normal use
                # ====================================
                # Bookkeeping of NixOS and systemd.
                !/etc/\\.(clean|updated)$
                # Clock drift.
                !/etc/adjtime$
                # Name servers from the current network.
                !/etc/resolv\\.conf
                # Saved Wi-Fi networks and VPNs.
                !/etc/NetworkManager/system-connections/
                # The system repository during an installation. Git shows changes to it.
                !/etc/nixos/
                # The default boot menu entry changes at every rebuild. The entries are checked.
                !/boot/loader/loader\\.conf$
                # systemd-boot writes a new seed at every boot.
                !/boot/loader/random-seed$
                # Caches, history and Nix state of the root user.
                !/root/\\.(cache|local/share|local/state|nix-defexpr|[a-z_]*history|lesshst|viminfo)
                # Servers SSH has seen before, and the sockets of its agent.
                !${home}/\\.ssh/(known_hosts|agent)
                !${home}/\\.ssh/ s
                # Colours that Caelestia writes when the wallpaper changes.
                !${home}/\\.config/hypr/scheme/current\\.
                # Caches of the shell.
                !${home}/\\.config/zsh/\\.(zcompdump|zsh_history|zsh_sessions)
                ${lib.concatMapStrings (path: "!${path}\n") cfg.files.ignore}
                # ====================================
                # The system
                # ====================================
                # Accounts, sudo, PAM, SSH and the systemd units.
                /etc Full
                # Boot loader, kernels and initrds.
                /boot Full
                # Programs at their traditional paths. NixOS only has sh, env and the program loader here.
                /(bin|sbin|lib|lib64|usr) Full
                # The numbers NixOS gave to users and groups.
                /var/lib/nixos Full
                # Users whose services run without a login.
                /var/lib/systemd/linger Full
                # Shell, SSH and systemd files of the root user.
                /root Full
                # Programs that `nix profile` or `nix-env` adds to PATH for everyone.
                /nix/var/nix/profiles/(default|per-user/root) Full

                # ====================================
                # Files in the home folder that start programs or grant access
                # ====================================
                # SSH keys, authorized_keys and settings.
                ${home}/\\.ssh Full
                # User services, and folders whose programs, timers or variables start with the session.
                ${home}/\\.config/(systemd|autostart|environment\\.d|user-tmpfiles\\.d|containers/systemd)(/|$) Full
                ${home}/\\.local/share/(systemd/user|dbus-1)(/|$) Full
                # Startup files of the shells.
                ${home}/\\.(bashrc|bash_profile|bash_login|bash_logout|profile|zshenv|zprofile|zshrc|zlogin|zlogout)$ Full
                ${home}/\\.config/zsh(/|$) Full
                # Git settings, which can run hooks and other programs, and hook templates.
                ${home}/\\.(gitconfig|git-templates?|githooks)(/|$) Full
                ${home}/\\.config/git(/|$) Full
                # Settings of the desktop, editor, direnv and Nix that can run programs.
                ${home}/\\.config/(hypr|nvim|direnv|nix)(/|$) Full
                # Programs that are found before the ones from the system.
                ${home}/\\.local/bin(/|$) Full
                ${home}/\\.nix-profile$ Full
                ${home}/\\.local/state/nix/(profile|profiles/profile)$ Full
              '';

              systemd.services.file-integrity = {
                description = "Check for unexpected changes to important files";
                onFailure = ["integrity-alert@%N.service"];
                serviceConfig =
                  sandbox
                  // {
                    ExecStart = "${lib.getExe fileIntegrity} check";
                    StateDirectory = "file-integrity";
                    StateDirectoryMode = "0700";
                    # Read home folders, but never write to them.
                    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#ProtectHome=
                    ProtectHome = "read-only";
                    # Root, but only with the right to read every file.
                    # See: https://man7.org/linux/man-pages/man7/capabilities.7.html
                    CapabilityBoundingSet = "CAP_DAC_READ_SEARCH";
                    MemoryDenyWriteExecute = true;
                    RestrictAddressFamilies = "none";
                    RestrictNamespaces = true;
                    SystemCallFilter = "@system-service";
                  };
              };

              systemd.timers.file-integrity = {
                description = "Check for unexpected changes to important files every day";
                wantedBy = ["timers.target"];
                timerConfig = {
                  # Not during startup, and again after a rebuild that changed this check.
                  # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.timer.html#OnActiveSec=
                  OnActiveSec = "15min";
                  # For a computer that stays on.
                  # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.timer.html#OnCalendar=
                  OnCalendar = "daily";
                };
              };
            })

            (lib.mkIf cfg.storeVerify.enable {
              systemd.services.store-verify = {
                description = "Check that the Nix store is undamaged";
                onFailure = ["integrity-alert@%N.service"];
                # Do not drain a battery. A desktop always counts as plugged in.
                # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.unit.html#ConditionACPower=
                unitConfig.ConditionACPower = true;
                serviceConfig =
                  sandbox
                  // {
                    ExecStart = lib.getExe storeVerify;
                    StateDirectory = "store-verify";
                    # Read at most this much per second, so games keep loading quickly.
                    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.resource-control.html#IOReadBandwidthMax=device%20bytes
                    IOReadBandwidthMax = "/nix/store 200M";
                    # Keep the files it reads from pushing everything else out of memory.
                    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.resource-control.html#MemoryHigh=bytes
                    MemoryHigh = "1G";
                    ProtectHome = true;
                    PrivateTmp = true;
                  };
              };

              systemd.timers.store-verify = {
                description = "Check every week that the Nix store is undamaged";
                wantedBy = ["timers.target"];
                timerConfig = {
                  # Not during startup.
                  # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.timer.html#OnActiveSec=
                  OnActiveSec = "30min";
                  # Try often, so a laptop on battery only waits a few hours. The check itself stops
                  # at once if the last good one is less than a week old.
                  # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.timer.html#OnCalendar=
                  OnCalendar = "00/4:00";
                };
              };
            })

            (lib.mkIf (cfg.files.enable || cfg.storeVerify.enable) {
              # Shows a desktop notification. If nobody is logged in, only the journal has the report.
              systemd.services."integrity-alert@" = {
                description = "Tell the user about %i";
                serviceConfig = {
                  Type = "oneshot";
                  User = user.name;
                  ExecStart = "${lib.getExe alert} %i";
                  # Sending the notification needs no other rights.
                  # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#Sandboxing
                  CapabilityBoundingSet = "";
                  NoNewPrivileges = true;
                  PrivateNetwork = true;
                  PrivateTmp = true;
                  ProtectHome = "read-only";
                  ProtectSystem = "strict";
                  RestrictAddressFamilies = "AF_UNIX";
                };
              };
            })
          ];
        };
      };
    }
  ];
}
