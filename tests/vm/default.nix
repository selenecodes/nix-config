# Security tests that boot a small virtual machine with the real modules of a host.
# Every .vm.nix file is one test, named after its path.
# Run them with `just vm-test [name]`. See ../README.md for how to add one.
{
  lib,
  pkgs,
  # The evaluated NixOS configuration of the host under test.
  hostConfig,
  hostName,
  # `options.repository.features.definitionsWithLocations`: every feature with its file.
  featureDefinitions,
}: let
  # feature "software/openssh.nix" is the NixOS module that modules/software/openssh.nix gives the host.
  feature = file: let
    records = lib.concatMap (definition: definition.value) (
      builtins.filter (definition: lib.hasSuffix "/modules/${file}" (toString definition.file)) featureDefinitions
    );
    facets = builtins.filter (facet: facet != null && lib.any (target: target == "*" || target == hostName) facet.targets) (
      map (record: record.nixos or null) records
    );
  in
    assert lib.assertMsg (facets != []) "modules/${file} has no NixOS feature for ${hostName}"; {
      imports = map (facet: lib.setDefaultModuleLocation "modules/${file}" facet.module) facets;
    };

  # The host without its hardware, desktop, containers and secrets.
  host = {pkgs, ...}: let
    username = hostConfig.myConfig.user.name;
  in {
    imports = map feature [
      "config/base/user.nix"
      "config/security/nix-mineral.nix"
      "software/openssh.nix"
      "software/zsh.nix"
    ];
    # user.nix hands this to Home Manager, which manages nobody here.
    _module.args.pkgsStable = pkgs;

    # Several modules set these, also ones that are left out here, so use what the host ends up with.
    boot = {
      inherit (hostConfig.boot) kernelPackages;
      # Stronger than the defaults of nix-mineral, which sets the same values, but weaker than a normal
      # definition, so a test can still switch on something that is off on the host.
      kernel.sysctl = lib.mapAttrs (_: lib.mkOverride 850) hostConfig.boot.kernel.sysctl;
    };
    networking = {
      nftables.enable = hostConfig.networking.nftables.enable;
      firewall = {
        inherit
          (hostConfig.networking.firewall)
          enable
          allowPing
          allowedTCPPortRanges
          allowedTCPPorts
          allowedUDPPortRanges
          allowedUDPPorts
          checkReversePath
          extraInputRules
          interfaces
          trustedInterfaces
          ;
      };
    };
    security = {
      # Set by the host's boot.nix, which also needs its hardware.
      inherit (hostConfig.security) protectKernelImage;
      sudo.wheelNeedsPassword = hostConfig.security.sudo.wheelNeedsPassword;
    };
    myConfig.user.name = username;
    users.users.${username} = {
      inherit (hostConfig.users.users.${username}) extraGroups;
    };
    virtualisation.cores = 2;
    system.stateVersion = hostConfig.system.stateVersion;
  };

  tests =
    lib.mapAttrs (name: file:
      pkgs.testers.runNixOSTest {
        imports = [(import file {inherit lib pkgs hostConfig feature host;})];
        name = "vm-${lib.replaceStrings ["/"] ["-"] name}";
        # Without KVM, finding the devices can take longer than the 5 minutes that Nixpkgs allows.
        defaults = {
          boot.initrd.systemd.settings.Manager.DefaultDeviceTimeoutSec = lib.mkForce "15min";
          systemd.settings.Manager.DefaultDeviceTimeoutSec = lib.mkForce "15min";
        };
      })
    # modules/config/security/impermanence.nix registers these two, with other arguments.
    (builtins.removeAttrs (import ../helpers/discover.nix {inherit lib;}).vm [
      "integration/impermanence-install"
      "unit/modules/config/security/impermanence"
    ]);
in
  tests // {all = pkgs.linkFarm "vm-tests" tests;}
