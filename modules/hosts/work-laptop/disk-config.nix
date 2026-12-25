{
  inputs,
  lib,
  ...
}: let
  # Keep the current installation until this host is provisioned with Disko.
  disk = null;
in {
  nixos.configurations.rwslaptop.module =
    if disk == null
    then {
      fileSystems."/" = {
        device = "/dev/mapper/cryptroot";
        fsType = "ext4";
      };

      fileSystems."/boot" = {
        device = "/dev/disk/by-uuid/38E5-4019";
        fsType = "vfat";
        options = ["fmask=0077" "dmask=0077"];
      };

      boot.initrd.luks.devices.cryptroot.device = "/dev/disk/by-uuid/b59fcce9-a0f4-4ed0-8ef1-96bff52f9dba";
    }
    else {
      imports = [
        inputs.disko.nixosModules.disko
        (import ../../../lib/encrypted-disk.nix {
          inherit disk;
          host = "rwslaptop";
          rollback = false;
        })
      ];

      users.users.selene.hashedPasswordFile = "/persist/private/selene.hash";
      sops.age.keyFile = lib.mkForce "/persist/private/age.txt";
    };
}
