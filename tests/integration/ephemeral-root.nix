{
  lib,
  self,
  nativeHosts,
}: let
  inherit (import ../helpers/ephemeral-root.nix {inherit lib self;}) hosts onHosts enabled;
in
  lib.optionalAttrs (nativeHosts self.nixosConfigurations != {}) {
    testEphemeralRootKeepsCompiledProfiles = {
      expr = let
        inherit (hosts.gayming.config) environment security;
        directories = lib.concatMap (storage: map (entry: entry.directory) storage.directories) (lib.attrValues environment.persistence);
      in {
        cache = lib.elem "/var/cache/apparmor-d" directories;
        aliases = security.apparmor-d.persistentStoragePaths == lib.attrNames environment.persistence;
      };
      expected = {
        cache = true;
        aliases = true;
      };
    };
    # A slow or full SSD, or a root that fills all RAM, only shows up much later.
    testLayoutUsesTrimAndLimitsTheRoot = {
      expr =
        lib.mapAttrs (_: config: {
          trim = config.boot.initrd.luks.devices.cryptroot.allowDiscards && config.services.fstrim.enable;
          # NixOS adds x-initrd.mount itself.
          root = lib.remove "x-initrd.mount" config.fileSystems."/".options;
        })
        enabled;
      expected = onHosts (_: {
        trim = true;
        root = ["mode=755" "size=8G"];
      });
    };
    # Swap on a disk would write files from the root, and secrets in memory, to it.
    testSwapStaysInMemory = {
      expr = let
        swap = config: {
          inherit (config.zramSwap) algorithm enable memoryPercent priority writebackDevice;
          disks = config.swapDevices;
        };
      in
        onHosts (host: swap host.config) // lib.mapAttrs' (name: config: lib.nameValuePair "${name} with an ephemeral root" (swap config)) enabled;
      expected =
        lib.genAttrs (lib.concatMap (name: [name "${name} with an ephemeral root"]) (lib.attrNames hosts))
        (_: {
          enable = true;
          algorithm = "zstd";
          priority = 5;
          memoryPercent = 50;
          writebackDevice = null;
          disks = [];
        });
    };
    testLayoutIsNotUsedByAHost = {
      expr = onHosts (host: host.options ? disko);
      expected = onHosts (_: false);
    };
  }
