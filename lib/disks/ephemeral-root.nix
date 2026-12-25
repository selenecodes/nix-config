# Disk layout for a NEW installation with an ephemeral root. No host and no installer uses it.
#
# Running this with disko ERASES the disk. There is no default disk on purpose.
# How to use it: docs/security/impermanence.md
# ephemeral-root-mounts.nix makes an installed host mount the same layout.
# See: https://github.com/nix-community/disko/blob/master/docs/reference.md
{
  # The whole disk, as /dev/disk/by-id/... These names do not change between boots.
  device,
  ...
}:
assert builtins.match "/dev/.+" device != null; {
  disko.devices = {
    # Empty after every boot. Without mode=755 every user could write to /.
    # It can use at most 8 GiB of RAM. Files that are not used can move to the compressed swap in
    # modules/config/system/zram.nix, so do not add noswap here.
    # See: https://docs.kernel.org/filesystems/tmpfs.html
    nodev."/" = {
      fsType = "tmpfs";
      mountOptions = ["mode=755" "size=8G"];
    };

    disk.main = {
      type = "disk";
      inherit device;
      content = {
        type = "gpt";
        partitions = {
          # UEFI can only start from an unencrypted partition.
          ESP = {
            name = "ESP";
            label = "boot";
            size = "2G";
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
              # AES-256 in XTS mode. Guessing the passphrase costs up to 2 GiB of memory and about 5
              # seconds per try on this computer. cryptsetup uses less if the computer is slower or
              # has less than 4 GiB of RAM, so the guide checks the result.
              # See: https://man7.org/linux/man-pages/man8/cryptsetup-luksFormat.8.html
              extraFormatArgs = [
                "--type"
                "luks2"
                "--cipher"
                "aes-xts-plain64"
                "--key-size"
                "512"
                "--pbkdf"
                "argon2id"
                "--pbkdf-memory"
                "2097152"
                "--pbkdf-parallel"
                "4"
                "--iter-time"
                "5000"
              ];
              # Tell the SSD which blocks are free, which keeps it fast. Someone with the disk can then
              # see how much of it is in use, but not what is on it.
              # See: https://man7.org/linux/man-pages/man5/crypttab.5.html
              settings.allowDiscards = true;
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
