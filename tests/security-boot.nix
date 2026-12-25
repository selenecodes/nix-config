{
  lib,
  self,
}: let
  desktop = self.nixosConfigurations.gayming;
  laptop = self.nixosConfigurations.rwslaptop;
  enable = host: options: (host.extendModules {modules = [{myConfig.security = options;}];}).config;
  signed = host: enable host {secureBoot.enable = true;};
  bootLoader = config: {
    signed = config.boot.lanzaboote.enable;
    unsigned = config.boot.loader.systemd-boot.enable;
    grub = config.boot.loader.grub.enable;
  };
  hasSbctl = config: lib.any (package: lib.getName package == "sbctl") config.environment.systemPackages;
  unlockOptions = config: config.boot.initrd.luks.devices.cryptroot.crypttabExtraOpts;
  failures = config: map (check: check.message) (builtins.filter (check: !check.assertion) config.assertions);
  encryptionWarnings = config: builtins.length (builtins.filter (lib.hasInfix "is not encrypted") config.warnings);
in {
  testBootIsUnchangedByDefault = {
    expr = map (host: bootLoader host.config) [desktop laptop];
    expected = lib.replicate 2 {
      signed = false;
      unsigned = true;
      grub = false;
    };
  };
  testSecureBootReplacesTheUnsignedLoader = {
    expr = map (host: bootLoader (signed host)) [desktop laptop];
    expected = lib.replicate 2 {
      signed = true;
      unsigned = false;
      grub = false;
    };
  };
  testSecureBootKeepsKeysAndMenuLimits = {
    expr = map (host: let
      config = signed host;
    in {
      inherit (config.boot.lanzaboote) pkiBundle configurationLimit allowUnsigned;
      inherit (config.boot.lanzaboote.settings) editor;
      sbctl = hasSbctl config;
    }) [desktop laptop];
    expected =
      map (configurationLimit: {
        inherit configurationLimit;
        pkiBundle = "/var/lib/sbctl";
        allowUnsigned = false;
        editor = false;
        sbctl = true;
      }) [
        desktop.config.boot.loader.systemd-boot.configurationLimit
        laptop.config.boot.loader.systemd-boot.configurationLimit
      ];
  };
  testSecureBootWarnsWithoutEncryption = {
    expr = map (host: encryptionWarnings (signed host)) [desktop laptop];
    expected = [1 0];
  };
  testDiskAsksForPassphraseByDefault = {
    expr = unlockOptions laptop.config;
    expected = [];
  };
  testYubikeyUnlocksTheLaptopDisk = {
    expr = let
      config = enable laptop {fido2Unlock.enable = true;};
    in {
      options = unlockOptions config;
      failures = failures config;
    };
    expected = {
      options = ["fido2-device=auto"];
      failures = [];
    };
  };
  # / can be a tmpfs, with the system on an encrypted disk below it.
  testYubikeyUnlocksADiskWithRootInMemory = {
    expr = let
      inherit
        ((laptop.extendModules {
          modules = [
            {
              myConfig.security.fido2Unlock.enable = true;
              fileSystems = lib.mkForce {
                "/" = {
                  device = "none";
                  fsType = "tmpfs";
                };
                "/nix" = {
                  device = "/dev/mapper/cryptroot";
                  fsType = "btrfs";
                };
              };
            }
          ];
        }))
        config
        ;
    in {
      options = unlockOptions config;
      failures = failures config;
    };
    expected = {
      options = ["fido2-device=auto"];
      failures = [];
    };
  };
  testYubikeyUnlockNeedsAnEncryptedDisk = {
    expr = map (lib.hasInfix "needs an encrypted root disk") (failures (enable desktop {fido2Unlock.enable = true;}));
    expected = [true];
  };
  testTpmToolsAreOptional = {
    expr = map (config: config.security.tpm2.enable) [laptop.config (enable laptop {tpm2.enable = true;})];
    expected = [false true];
  };
}
