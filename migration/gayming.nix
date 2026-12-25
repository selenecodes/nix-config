# Import from gayming/hardware-configuration.nix after conversion only.
{luksUUID}:
import ./unlock.nix {
  device = "/dev/disk/by-uuid/${luksUUID}";
  driver = "r8169";
  interface = "enp12s0";
}
