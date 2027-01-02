{
  lib,
  self,
  nativeHosts,
}:
lib.optionalAttrs (nativeHosts self.nixosConfigurations != {}) {
  testLayoutNeedsAnExplicitDisk = {
    expr = import ../../../../lib/disks/ephemeral-root.nix {device = "";};
    expectedError.type = "AssertionError";
  };
}
