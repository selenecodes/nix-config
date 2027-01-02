{
  lib,
  self,
  nativeHosts,
}: let
  inherit (import ../../../../helpers/ephemeral-root.nix {inherit lib self;}) hosts onHosts fileSystems extend enabled;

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
in
  lib.optionalAttrs (nativeHosts self.nixosConfigurations != {}) {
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
    testNormalRootRefusesImpermanence = {
      expr = ownFailures (extend hosts.rwslaptop {});
      expected = ["/ must" "/home must" "/nix must" "/persist must"];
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
  }
