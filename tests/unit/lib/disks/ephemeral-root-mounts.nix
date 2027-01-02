{
  lib,
  self,
  nativeHosts,
}: let
  inherit (import ../../../helpers/ephemeral-root.nix {inherit lib self;}) onHosts enabled;
in
  lib.optionalAttrs (nativeHosts self.nixosConfigurations != {}) {
    # This test tests the scrub settings of each host with the ephemeral root to ensure the scrub
    # checks the disk and not the root, where it would fail every month because that is in memory.
    testMonthlyScrubChecksOnlyBtrfsFilesystems = {
      expr =
        lib.mapAttrs (_: config: {
          inherit (config.services.btrfs.autoScrub) enable interval;
          onDisk = map (path: config.fileSystems.${path}.fsType) config.services.btrfs.autoScrub.fileSystems;
        })
        enabled;
      expected = onHosts (_: {
        enable = true;
        interval = "monthly";
        onDisk = ["btrfs"];
      });
    };
  }
