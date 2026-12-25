{pkgs, ...}: {
  boot.initrd.systemd.services.restore-blank-root = {
    description = "Restore the blank gayming Btrfs root before mounting it";
    requiredBy = ["sysroot.mount"];
    before = ["sysroot.mount"];
    requires = ["dev-mapper-cryptroot.device"];
    after = ["dev-mapper-cryptroot.device"];
    unitConfig.DefaultDependencies = false;
    serviceConfig.Type = "oneshot";
    serviceConfig.RemainAfterExit = true;
    path = [pkgs.btrfs-progs pkgs.util-linux pkgs.coreutils];
    script = ''
      set -eu
      top=/run/gayming-btrfs
      mkdir -p "$top"
      mount -t btrfs -o subvolid=5,compress=zstd,noatime /dev/mapper/cryptroot "$top"
      trap 'umount "$top"' EXIT
      test ! -L "$top/root-blank"
      test "$(btrfs property get -ts "$top/root-blank" ro)" = ro=true
      for dir in nix persist lib log; do
        btrfs subvolume show "$top/$dir" >/dev/null
      done
      if test -e "$top/root"; then
        test ! -L "$top/root"
        btrfs subvolume show "$top/root" >/dev/null
        btrfs subvolume delete -R "$top/root"
      fi
      btrfs subvolume snapshot "$top/root-blank" "$top/root"
    '';
  };
  boot.tmp.useTmpfs = true;
  services.btrfs.autoScrub = {
    enable = true;
    interval = "weekly";
    fileSystems = ["/"];
  };
  environment.persistence."/persist" = {
    directories = [
      "/etc/ssh"
      "/etc/NetworkManager/system-connections"
      "/etc/nixos"
      "/var/spool"
      "/srv"
    ];
    files = ["/etc/machine-id"];
  };
}
