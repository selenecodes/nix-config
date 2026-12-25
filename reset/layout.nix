{
  host,
  disk,
}: {lib, ...}: let
  gaming = host == "gayming";
  volume = mountpoint: {
    inherit mountpoint;
    mountOptions = ["compress=zstd" "noatime"];
  };
in {
  disko.devices.disk.main = {
    type = "disk";
    device = disk;
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          size = "2G";
          label = "${host}-esp";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = ["umask=0077" "nosuid" "nodev" "noexec"];
          };
        };
        luks = {
          size = "100%";
          label = "${host}-luks";
          content = {
            type = "luks";
            name = "cryptroot";
            passwordFile = "/run/${host}-reset/luks";
            extraFormatArgs = ["--type luks2" "--cipher aes-xts-plain64" "--key-size 512" "--pbkdf argon2id"];
            settings.allowDiscards = gaming;
            content = {
              type = "btrfs";
              subvolumes = {
                "/root" = volume "/";
                "/nix" = volume "/nix";
                "/persist" = volume "/persist";
                "/log" = volume "/var/log";
                "/lib" = volume "/var/lib";
              };
              postCreateHook = lib.optionalString gaming ''
                top=$(mktemp -d)
                mount -t btrfs -o subvolid=5 /dev/mapper/cryptroot "$top"
                btrfs subvolume snapshot -r "$top/root" "$top/root-blank"
                umount "$top"
                rmdir "$top"
              '';
            };
          };
        };
      };
    };
  };
  fileSystems = lib.genAttrs ["/persist" "/var/lib" "/var/log"] (_: {neededForBoot = true;});
}
