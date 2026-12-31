{
  lib,
  linuxHosts,
}: let
  hosts = lib.getAttrs ["gayming" "rwslaptop"] linuxHosts;
  onHosts = check: lib.mapAttrs (_: check) hosts;

  # What a host imports after an installation with lib/disks/ephemeral-root.nix.
  mounts = import ../../../lib/disks/ephemeral-root-mounts.nix;
  inherit (mounts) fileSystems;
  extend = host: module: (host.extendModules {modules = [module {myConfig.security.impermanence.enable = true;}];}).config;
  enabled = {
    # Already installed with this layout, so its real configuration is tested.
    gayming = hosts.gayming.config;
    # Still has one ext4 root, so this is what it would be after the move.
    rwslaptop = extend hosts.rwslaptop {
      fileSystems = lib.mkForce fileSystems;
      boot.initrd.luks.devices = lib.mkForce mounts.boot.initrd.luks.devices;
      inherit (mounts) services;
    };
  };

  # One laptop with every mistake, because each extra host takes seconds to evaluate.
  brokenLaptop = extend hosts.rwslaptop {
    fileSystems = lib.mkForce (lib.recursiveUpdate fileSystems {
      # Every user could write to this root.
      "/".options = ["size=2G"];
      # sops would not find its key.
      "/home".neededForBoot = false;
      "/nix".fsType = "tmpfs";
      "/persist".neededForBoot = false;
    });
    users.users.selene.hashedPasswordFile = "/etc/password";
  };
  laptopWithNewService = extend hosts.rwslaptop {
    systemd.services.example.serviceConfig.StateDirectory = ["one two:alias" "systemd/inside" "%i"];
    users = {
      groups.example = {};
      users.example = {
        isSystemUser = true;
        group = "example";
        home = "/var/lib/example-home";
        createHome = true;
      };
    };
  };

  failures = config: map (entry: entry.message) (builtins.filter (entry: !entry.assertion) config.assertions);
  # Which of our own assertions fail, by the first words of their message.
  ownFailures = config: let
    messages = failures config;
  in
    builtins.filter (start: lib.any (lib.hasPrefix "impermanence: ${start}") messages) ["/ must" "/home must" "/nix must" "/persist must" "the password"];
in {
  # This test tests installed layouts to ensure only migrated machines use a temporary root.
  testOnlyInstalledHostsUseImpermanence = {
    expr = onHosts (host: {
      inherit (host.config.myConfig.security.impermanence) enable;
      persisted = lib.attrNames host.config.environment.persistence;
      root = host.config.fileSystems."/".fsType;
    });
    expected = {
      gayming = {
        enable = true;
        persisted = ["/persist"];
        root = "tmpfs";
      };
      rwslaptop = {
        enable = false;
        persisted = [];
        root = "ext4";
      };
    };
  };
  # The most important test: the option alone must never build on a normal root.
  # This test tests an ordinary root to ensure enabling persistence requires a matching layout.
  testNormalRootRefusesImpermanence = {
    expr = ownFailures (extend hosts.rwslaptop {});
    expected = ["/ must" "/home must" "/nix must" "/persist must"];
  };
  # This test tests invalid paths to ensure boot cannot hide passwords or secrets.
  testUnsafeMountsAndVolatilePasswordFilesAreRejected = {
    expr = ownFailures brokenLaptop;
    expected = ["/ must" "/home must" "/nix must" "/persist must" "the password"];
  };
  # This test tests the documented layout to ensure both hosts can activate after migration.
  testDocumentedLayoutIsAccepted = {
    expr = lib.mapAttrs (_: failures) enabled;
    expected = onHosts (_: []);
  };
  # nixpkgs writes some modes as a number, which the persistence module refuses.
  # This test tests directory modes to ensure persisted state retains valid permissions.
  testEveryKeptFolderHasAValidMode = {
    expr = lib.mapAttrs (_: config: builtins.filter (entry: builtins.match "[0-7]{3,4}" entry.mode == null) config.environment.persistence."/persist".directories) enabled;
    expected = onHosts (_: []);
  };
  # This test tests persistent directories to ensure critical keys and service data survive reboot.
  testImportantStateIsKept = {
    expr = let
      always = [
        "/etc/NetworkManager/system-connections"
        "/etc/machine-id"
        "/home"
        "/nix"
        "/var/lib/NetworkManager"
        "/var/lib/bluetooth"
        "/var/lib/containers"
        "/var/lib/docker"
        "/var/lib/nixos"
        "/var/lib/sbctl"
        "/var/lib/systemd"
        "/var/log"
        "/var/tmp"
      ];
      perHost = {
        gayming = ["/etc/ssh/ssh_host_ed25519_key" "/var/lib/basalt" "/var/lib/tailscale"];
        rwslaptop = ["/var/lib/fwupd"];
      };
    in
      lib.mapAttrs (name: config: lib.subtractLists config.myConfig.security.impermanence.keptPaths (always ++ perHost.${name})) enabled;
    expected = onHosts (_: []);
  };
  # A service that is added later must not lose its state.
  # This test tests new service state to ensure declarative services do not silently lose data.
  testNewServiceStateIsKept = {
    expr = lib.subtractLists hosts.rwslaptop.config.myConfig.security.impermanence.keptPaths laptopWithNewService.myConfig.security.impermanence.keptPaths;
    expected = ["/var/lib/example-home" "/var/lib/one" "/var/lib/two"];
  };
  # A slow or full SSD, or a root that fills all RAM, only shows up much later.
  # This test tests TRIM and tmpfs limits to ensure the root cannot consume all memory.
  testLayoutUsesTrimAndLimitsTheRoot = {
    expr =
      lib.mapAttrs (_: config: {
        trim = config.boot.initrd.luks.devices.cryptroot.allowDiscards && config.services.fstrim.enable;
        # NixOS adds x-initrd.mount itself.
        root = lib.remove "x-initrd.mount" config.fileSystems."/".options;
      })
      enabled;
    expected = onHosts (_: {
      trim = true;
      root = ["mode=755" "size=8G"];
    });
  };
  # Scrubbing / would fail every month, because it is in memory.
  # This test tests scrub scheduling to ensure checks cover the physical disk.
  testScrubChecksTheDisk = {
    expr =
      lib.mapAttrs (_: config: {
        inherit (config.services.btrfs.autoScrub) enable interval;
        onDisk = map (path: config.fileSystems.${path}.fsType) config.services.btrfs.autoScrub.fileSystems;
      })
      enabled;
    expected = onHosts (_: {
      enable = true;
      interval = "monthly";
      onDisk = ["btrfs"];
    });
  };
  # Swap on a disk would write files from the root, and secrets in memory, to it.
  # This test tests swap configuration to ensure secrets stay off disk on both layouts.
  testSwapStaysInMemory = {
    expr = let
      swap = config: {
        inherit (config.zramSwap) algorithm enable memoryPercent priority writebackDevice;
        disks = config.swapDevices;
      };
    in
      onHosts (host: swap host.config) // lib.mapAttrs' (name: config: lib.nameValuePair "${name} with an ephemeral root" (swap config)) enabled;
    expected =
      lib.genAttrs (lib.concatMap (name: [name "${name} with an ephemeral root"]) (lib.attrNames hosts))
      (_: {
        enable = true;
        algorithm = "zstd";
        priority = 5;
        memoryPercent = 50;
        writebackDevice = null;
        disks = [];
      });
  };
  # This test tests host imports to ensure normal activation cannot repartition a machine.
  testLayoutIsNotUsedByAHost = {
    expr = onHosts (host: host.options ? disko);
    expected = onHosts (_: false);
  };
}
