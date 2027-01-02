{
  lib,
  self,
  nativeHosts,
}:
lib.optionalAttrs (nativeHosts self.nixosConfigurations != {}) {
  # This test tests the disk layout with an empty device to ensure nobody can format a disk without
  # naming it.
  testLayoutIsRejectedWithoutDisk = {
    expr = import ../../../../lib/disks/ephemeral-root.nix {device = "";};
    expectedError.type = "AssertionError";
  };
}
