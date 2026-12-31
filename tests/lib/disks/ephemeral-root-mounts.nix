_: let
  mounts = import ../../../lib/disks/ephemeral-root-mounts.nix;
in {
  # This test tests early mount dependencies to ensure credentials and packages are available at boot.
  testPersistentMountsUseUnlockedStorageBeforeLogin = {
    expr = map (path: let mount = mounts.fileSystems.${path}; in mount.neededForBoot && mount.device == "/dev/mapper/cryptroot") ["/home" "/nix" "/persist"];
    expected = [true true true];
  };
}
