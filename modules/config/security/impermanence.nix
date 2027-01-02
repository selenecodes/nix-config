# Ephemeral root: / is empty after every boot, and only listed state is kept on /persist.
#
# Off by default. It cannot be enabled on the current hosts, because they have one ext4 root.
# It needs a new disk layout first. Read docs/security/impermanence.md before turning it on.
{inputs, ...}: let
  storage = "/persist";

  module = {
    config,
    lib,
    options,
    pkgs,
    ...
  }: let
    cfg = config.myConfig.security.impermanence;
    user = config.users.users.${config.myConfig.user.name};
    isUnder = parent: path: path == parent || lib.hasPrefix "${parent}/" path;
    private = directory: {
      inherit directory;
      mode = "0700";
    };

    # State that is not declared by a service.
    baseDirectories =
      [
        # Where NixOS looks for a configuration by default.
        "/etc/nixos"
        # When each user last logged in.
        "/var/lib/lastlog"
        # Which numbers belong to which users and groups. Without it, a user can get another number
        # after a reboot and lose access to its own files. Also holds the ranges for rootless Podman.
        # See: https://github.com/nix-community/impermanence#module-usage
        "/var/lib/nixos"
        # State of services that run under a temporary user.
        # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#DynamicUser=
        (private "/var/lib/private")
        # Secure Boot keys. Losing them means enrolling new ones in the firmware. Always kept, because
        # the keys are made before Secure Boot is turned on.
        (private "/var/lib/sbctl")
        # Random seed, last run of timers, crash dumps, screen brightness, clock and lingering users.
        # See: https://systemd.io/BUILDING_IMAGES/
        "/var/lib/systemd"
        # The journal and other logs.
        "/var/log"
        # NVIDIA saves all video memory here during suspend (modules/software/nvidia.nix). On a tmpfs
        # root that would fill the RAM.
        {
          directory = "/var/tmp";
          mode = "1777";
        }
      ]
      # Wi-Fi and VPN connections, with their passwords.
      ++ lib.optional config.networking.networkmanager.enable (private "/etc/NetworkManager/system-connections")
      # Pairing keys.
      ++ lib.optional config.hardware.bluetooth.enable (private "/var/lib/bluetooth")
      # Thunderbolt docks that may connect.
      ++ lib.optional config.services.hardware.bolt.enable "/var/lib/boltd"
      # Compiled AppArmor profiles. Without them, every boot compiles about 1,600 profiles again.
      ++ lib.optional config.security.apparmor-d.enable (private "/var/cache/apparmor-d")
      # Printers.
      ++ lib.optional config.services.printing.enable "/var/lib/cups"
      # Fingerprints.
      ++ lib.optional config.services.fprintd.enable (private "/var/lib/fprint")
      # The chosen power profile.
      ++ lib.optional config.services.power-profiles-daemon.enable "/var/lib/power-profiles-daemon"
      # The identity of this machine on the tailnet.
      ++ lib.optional config.services.tailscale.enable (private "/var/lib/tailscale")
      # Battery history.
      ++ lib.optional config.services.upower.enable "/var/lib/upower"
      # Images, containers and volumes, including the ones Bifrost and Basalt use.
      ++ lib.optional config.virtualisation.docker.enable {
        directory = "/var/lib/docker";
        mode = "0710";
      }
      # The same for Podman as root. Rootless Podman keeps them in the home folder.
      ++ lib.optional config.virtualisation.podman.enable "/var/lib/containers";

    # State that is declared by a service.
    # Read from the configuration, so a service that is added later keeps its state too.
    # For example Basalt's models, NetworkManager, fwupd, USBGuard and the file integrity database.
    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#RuntimeDirectory=
    serviceDirectories =
      lib.concatMap (service: let
        inherit (service) serviceConfig;
        value = serviceConfig.StateDirectory or null;
        names = lib.optionals (value != null) (lib.concatMap (lib.splitString " ") (lib.toList value));
      in
        map (name: {
          directory = "/var/lib/${lib.head (lib.splitString ":" name)}";
          mode = toString (serviceConfig.StateDirectoryMode or "0755");
        })
        # /var/lib/private already covers DynamicUser. A name with % is only known at run time.
        (builtins.filter (name: name != "" && !(lib.hasInfix "%" name) && !(serviceConfig.DynamicUser or false)) names))
      (builtins.filter (service: service.enable) (lib.attrValues config.systemd.services));

    # Service users whose home folder is their state.
    homeDirectories = map (account: {
      directory = account.home;
      user = account.name;
      inherit (account) group;
      mode = account.homeMode;
    }) (builtins.filter (account: account.enable && account.createHome && lib.hasPrefix "/var/lib/" account.home) (lib.attrValues config.users.users));

    pathOf = entry: entry.directory or entry;
    # Keep one entry per folder, and none inside another one.
    addMissing = known: entry:
      if lib.any (other: isUnder (pathOf other) (pathOf entry)) known
      then known
      else known ++ [entry];
    byPath = lib.sort (a: b: pathOf a < pathOf b);
    directories = lib.foldl' addMissing baseDirectories (byPath homeDirectories ++ byPath serviceDirectories);

    files =
      # Identifies this installation. The journal and NetworkManager depend on it.
      # See: https://www.freedesktop.org/software/systemd/man/latest/machine-id.html
      ["/etc/machine-id"]
      # Without these, every boot looks like another server to SSH clients.
      ++ lib.optionals config.services.openssh.enable (
        lib.concatMap (key: [key.path "${key.path}.pub"]) config.services.openssh.hostKeys
      );

    # A real disk filesystem that is there before activation starts.
    isOnDisk = path: let
      fileSystem = config.fileSystems.${path} or null;
    in
      fileSystem != null && builtins.elem fileSystem.fsType ["btrfs" "ext4" "xfs"];
    isEarly = path: isOnDisk path && config.fileSystems.${path}.neededForBoot;
    root = config.fileSystems."/";
  in {
    imports = [inputs.impermanence.nixosModules.impermanence];

    options.myConfig.security.impermanence = {
      enable = lib.mkEnableOption "an ephemeral root, which needs its own disk layout";
      keptPaths = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        readOnly = true;
        description = "Everything that stays after a reboot. Also filled in while the option is off, for scripts/impermanence-report.sh.";
        default = ["/boot" "/home" "/nix" storage] ++ map pathOf directories ++ files;
      };
    };

    config = lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = root.fsType == "tmpfs" && lib.any (option: builtins.elem option ["mode=755" "mode=0755"]) root.options;
          message = "impermanence: / must be a tmpfs with mode=755. This host still has a normal root, so read docs/security/impermanence.md first.";
        }
        {
          assertion = isEarly storage;
          message = "impermanence: ${storage} must be its own btrfs, ext4 or xfs filesystem with neededForBoot = true.";
        }
        {
          assertion = isOnDisk "/nix";
          message = "impermanence: /nix must be its own btrfs, ext4 or xfs filesystem.";
        }
        {
          # Also early, because sops reads its key from the home folder during activation.
          assertion = isEarly "/home";
          message = "impermanence: /home must be its own btrfs, ext4 or xfs filesystem with neededForBoot = true.";
        }
        {
          assertion = !(options ? sops) || lib.any (parent: isUnder parent (toString config.sops.age.keyFile)) ["/home" storage];
          message = "impermanence: the sops age key must be in /home or ${storage}, or no secret can be decrypted after a reboot.";
        }
        {
          # /etc/shadow is empty after a reboot, so a password set with passwd is gone.
          assertion = user.hashedPasswordFile != null && isUnder storage user.hashedPasswordFile;
          message = "impermanence: the password of ${user.name} must come from a hashedPasswordFile in ${storage}, or nobody can log in after a reboot.";
        }
      ];

      environment.persistence.${storage} = {
        inherit directories files;
        # Do not show every kept folder as a drive in the file manager.
        hideMounts = true;
      };

      # Do not show the first-use warning of sudo. It would come back after every reboot.
      # See: https://www.sudo.ws/docs/man/sudoers.man/#lecture
      security.sudo.extraConfig = "Defaults lecture = never";

      users = {
        # Passwords only come from the file below, so a wrong file is noticed at the switch and not
        # after the next reboot. Change the password by writing a new hash to the file.
        # See: https://nixos.org/manual/nixos/unstable/options#opt-users.mutableUsers
        mutableUsers = false;
        users.${config.myConfig.user.name}.hashedPasswordFile = lib.mkDefault "${storage}/passwords/${config.myConfig.user.name}";
      };

      # Nix cannot see what is on the disk, so check that before the switch.
      system.preSwitchChecks.impermanence = ''
        # nh runs this without grep and find in PATH. A missing find would hide missing files.
        PATH=${lib.makeBinPath [pkgs.gnugrep pkgs.findutils]}
        password_file=${lib.escapeShellArg (toString user.hashedPasswordFile)}
        # The start of a hash alone is not enough: a copy that was cut off also locks you out.
        if ! grep -qE '^\$[0-9a-z]+\$[^:[:space:]]{20,}$' "$password_file"; then
          echo "$password_file has no password hash, so nobody could log in."
          exit 1
        fi
        # During an installation, / only holds files that NixOS just made and makes again at the first
        # boot. nixos-install sets this variable.
        [[ "''${NIXOS_INSTALL_BOOTLOADER:-}" != 1 ]] || exit 0
        has_files() { [[ -n "$(find "$1" -type f -print -quit 2> /dev/null)" ]]; }
        for path in ${lib.escapeShellArgs (lib.remove "/var/tmp" (map pathOf directories) ++ files)}; do
          if has_files "$path" && ! has_files "${storage}$path"; then
            echo "$path is not in ${storage} yet. Copy it first, or it seems empty after the switch."
            exit 1
          fi
        done
      '';
    };
  };
in {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        inherit module;
      };
    }
  ];

  # These boot virtual machines, so they are not in `checks`. The guide has the commands.
  perSystem = {
    lib,
    pkgs,
    system,
    ...
  }: {
    legacyPackages = lib.optionalAttrs (system == "x86_64-linux") (lib.mapAttrs (_: file:
      pkgs.callPackage file {
        inherit module;
        # The hosts have it too, and the kept state depends on it.
        apparmorModule = (lib.head (import ./apparmor.nix {inherit inputs;}).repository.features).nixos.module;
        sopsModule = inputs.sops-nix.nixosModules.sops;
        sopsTestAssets = "${inputs.sops-nix}/pkgs/sops-install-secrets/test-assets";
      }) {
      vm-test-impermanence = ../../../tests/unit/modules/config/security/impermanence.vm.nix;
      vm-test-impermanence-install = ../../../tests/integration/impermanence-install.vm.nix;
    });
  };
}
