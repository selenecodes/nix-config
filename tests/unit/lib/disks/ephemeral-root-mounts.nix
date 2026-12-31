{
  lib,
  self,
  nativeHosts,
}: let
  inherit (import ../../../helpers/ephemeral-root.nix {inherit lib self;}) onHosts enabled;
in
  lib.optionalAttrs (nativeHosts self.nixosConfigurations != {}) {
    # Scrubbing / would fail every month, because it is in memory.
    testScrubChecksTheDisk = {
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
