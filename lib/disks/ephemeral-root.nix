# Disk layout for a NEW installation with an ephemeral root. No host and no installer uses it.
#
# Running this with disko ERASES the disk. There is no default disk on purpose.
# How to use it: docs/security/impermanence.md
# See: https://github.com/nix-community/disko/blob/master/docs/reference.md
{
  # The whole disk, as /dev/disk/by-id/... These names do not change between boots.
  device,
  ...
}:
assert builtins.match "/dev/.+" device != null; {
  disko.devices = {
    # Empty after every boot. Without mode=755 every user could write to /.
    # See: https://docs.kernel.org/filesystems/tmpfs.html
    nodev."/" = {
      fsType = "tmpfs";
      mountOptions = ["mode=755"];
    };

    disk.main = {
      type = "disk";
      inherit device;
      content = {
        type = "gpt";
        partitions = {
          # UEFI can only start from an unencrypted partition.
          ESP = {
            size = "1G";
            type = "EF00";
            content = {
              type = "filesystem";
              format = "vfat";
              mountpoint = "/boot";
              # Only root can read it.
              mountOptions = ["umask=0077"];
            };
          };
          # Everything else is encrypted. disko asks for the passphrase.
          # See: https://github.com/nix-community/disko/blob/master/example/luks-btrfs-subvolumes.nix
          root = {
            size = "100%";
            content = {
              type = "luks";
              name = "cryptroot";
              extraFormatArgs = ["--type" "luks2"];
              # Subvolumes share the free space, so nothing needs a fixed size.
              # See: https://btrfs.readthedocs.io/en/latest/Subvolumes.html
              content = {
                type = "btrfs";
                subvolumes =
                  builtins.mapAttrs (_: mountpoint: {
                    inherit mountpoint;
                    mountOptions = ["compress=zstd" "noatime"];
                  }) {
                    "@home" = "/home";
                    "@nix" = "/nix";
                    "@persist" = "/persist";
                  };
              };
            };
          };
        };
      };
    };
  };
}
