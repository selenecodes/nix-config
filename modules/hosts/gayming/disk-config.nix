{
  inputs,
  lib,
  ...
}: let
  # Keep the current installation until this host is provisioned with Disko.
  disk = null;
in {
  nixos.configurations.gayming.module =
    if disk == null
    then {
      fileSystems."/" = {
        device = "/dev/disk/by-uuid/613bdf8d-9f16-4368-a61f-7042c9f9daf6";
        fsType = "ext4";
        options = ["noatime"];
      };

      # fmask=0077/dmask=0077 restricts /boot to root-only (600/700), silencing
      # the bootctl random-seed security warning.
      # https://wiki.nixos.org/wiki/Bootloader
      # https://www.freedesktop.org/software/systemd/man/bootctl.html
      fileSystems."/boot" = {
        device = "/dev/disk/by-uuid/12CE-A600";
        fsType = "vfat";
        options = ["fmask=0077" "dmask=0077"];
      };
    }
    else {
      imports = [
        inputs.disko.nixosModules.disko
        (import ../../../lib/encrypted-disk.nix {
          inherit disk;
          host = "gayming";
          rollback = true;
        })
        inputs.impermanence.nixosModules.impermanence
        ./_rollback.nix
        ./_home.nix
        ./_hardening.nix
      ];
      users.mutableUsers = false;
      users.users.selene.hashedPasswordFile = "/persist/private/selene.hash";
      sops.age.keyFile = lib.mkForce "/persist/private/age.txt";
    };
}
