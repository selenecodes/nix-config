{
  lib,
  self,
  nativeHosts,
}: let
  inherit (import ../helpers/ephemeral-root.nix {inherit lib self;}) hosts onHosts enabled;
in
  lib.optionalAttrs (nativeHosts self.nixosConfigurations != {}) {
    # This test tests AppArmor together with the ephemeral root of gayming to ensure the compiled
    # profiles are kept after a reboot and the profiles also apply to files in the persistent storage.
    testEphemeralRootKeepsCompiledAppArmorProfiles = {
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
    # This test tests the disk and root options of each host with the ephemeral root to ensure the SSD
    # does not slow down and the root cannot fill all RAM, which would both only show up much later.
    testEphemeralRootLayoutAllowsTrimAndLimitsRootSize = {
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
    # This test tests the swap settings of each host, with its own layout and with the ephemeral root
    # to ensure files from the root and secrets in memory are never written to a disk through swap.
    testSwapStaysInMemoryWithAndWithoutEphemeralRoot = {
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
    # This test tests whether the disko module is part of a host to ensure the layout that erases a
    # disk is only used by the installer and never by a running system.
    testHostsDoNotLoadDisko = {
      expr = onHosts (host: host.options ? disko);
      expected = onHosts (_: false);
    };
  }
