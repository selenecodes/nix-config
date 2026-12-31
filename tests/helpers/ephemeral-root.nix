# Both NixOS hosts with the layout of lib/disks/ephemeral-root.nix.
{
  lib,
  self,
}: let
  inherit (import ./nixos-hosts.nix {inherit lib self;}) hosts;
  onHosts = check: lib.mapAttrs (_: check) hosts;

  # What a host imports after an installation with lib/disks/ephemeral-root.nix.
  mounts = import ../../lib/disks/ephemeral-root-mounts.nix;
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
in {
  inherit hosts onHosts fileSystems extend enabled;
}
