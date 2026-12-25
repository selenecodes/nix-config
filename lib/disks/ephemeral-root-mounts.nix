# NixOS module that mounts the disk layout of ephemeral-root.nix. No host uses it yet.
#
# A host imports this instead of the filesystems in its hardware-configuration.nix.
# How to use it: docs/security/impermanence.md
let
  # Only the mount options are read, so the disk does not matter here.
  inherit (import ./ephemeral-root.nix {device = "/dev/null";}) disko;
  inherit (disko.devices.disk.main.content) partitions;
  luks = partitions.root.content;

  # disko names each partition after its place in the layout.
  # See: https://github.com/nix-community/disko/blob/master/lib/types/gpt.nix
  partition = name: "/dev/disk/by-partlabel/disk-main-${name}";

  subvolumes = builtins.listToAttrs (map (name: let
    subvolume = luks.content.subvolumes.${name};
  in {
    name = subvolume.mountpoint;
    value = {
      device = "/dev/mapper/${luks.name}";
      fsType = "btrfs";
      options = ["subvol=${name}"] ++ subvolume.mountOptions;
      # Passwords and secrets are read before the other filesystems are mounted.
      neededForBoot = true;
    };
  }) (builtins.attrNames luks.content.subvolumes));
in {
  fileSystems =
    {
      "/" = {
        device = "none";
        inherit (disko.devices.nodev."/") fsType;
        options = disko.devices.nodev."/".mountOptions;
      };
      "/boot" = {
        device = partition "ESP";
        fsType = partitions.ESP.content.format;
        options = partitions.ESP.content.mountOptions;
      };
    }
    // subvolumes;

  boot.initrd.luks.devices.${luks.name} = {
    device = partition "root";
    inherit (luks.settings) allowDiscards;
  };
}
