{
  lib,
  self,
}: let
  hosts = lib.getAttrs ["gayming" "rwslaptop"] self.nixosConfigurations;
  onHosts = check: lib.mapAttrs (_: check) hosts;

  # Example devices. They exist on no machine.
  layout = import ../lib/disks/ephemeral-root.nix {device = "/dev/disk/by-id/example";};
  subvolumes = layout.disko.devices.disk.main.content.partitions.root.content.content.subvolumes;
  fileSystems =
    {
      "/" = {
        device = "none";
        fsType = "tmpfs";
        options = layout.disko.devices.nodev."/".mountOptions;
      };
    }
    // lib.mapAttrs' (name: subvolume:
      lib.nameValuePair subvolume.mountpoint {
        device = "/dev/mapper/example";
        fsType = "btrfs";
        neededForBoot = subvolume.mountpoint != "/nix";
        options = ["subvol=${name}"] ++ subvolume.mountOptions;
      })
    subvolumes;
  extend = host: module: (host.extendModules {modules = [module {myConfig.security.impermanence.enable = true;}];}).config;
  enabled = onHosts (host: extend host {fileSystems = lib.mkForce fileSystems;});
  currentDisks = onHosts (host: extend host {});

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
  testImpermanenceIsOffByDefault = {
    expr = onHosts (host: {
      inherit (host.config.myConfig.security.impermanence) enable;
      persisted = host.config.environment.persistence;
      root = host.config.fileSystems."/".fsType;
    });
    expected = onHosts (_: {
      enable = false;
      persisted = {};
      root = "ext4";
    });
  };
  # The most important test: the option alone must never build on the disks of today.
  testCurrentDisksRefuseImpermanence = {
    expr = lib.mapAttrs (_: ownFailures) currentDisks;
    expected = onHosts (_: ["/ must" "/home must" "/nix must" "/persist must"]);
  };
  testMistakesAreRefused = {
    expr = ownFailures brokenLaptop;
    expected = ["/ must" "/home must" "/nix must" "/persist must" "the password"];
  };
  testDocumentedLayoutIsAccepted = {
    expr = lib.mapAttrs (_: failures) enabled;
    expected = onHosts (_: []);
  };
  # nixpkgs writes some modes as a number, which the persistence module refuses.
  testEveryKeptFolderHasAValidMode = {
    expr = lib.mapAttrs (_: config: builtins.filter (entry: builtins.match "[0-7]{3,4}" entry.mode == null) config.environment.persistence."/persist".directories) enabled;
    expected = onHosts (_: []);
  };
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
  testNewServiceStateIsKept = {
    expr = lib.subtractLists hosts.rwslaptop.config.myConfig.security.impermanence.keptPaths laptopWithNewService.myConfig.security.impermanence.keptPaths;
    expected = ["/var/lib/example-home" "/var/lib/one" "/var/lib/two"];
  };
  testLayoutNeedsAnExplicitDisk = {
    expr = import ../lib/disks/ephemeral-root.nix {device = "";};
    expectedError.type = "AssertionError";
  };
  testLayoutIsNotUsedByAHost = {
    expr = onHosts (host: host.options ? disko);
    expected = onHosts (_: false);
  };
}
