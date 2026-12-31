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
  testDiskAsksForPassphraseByDefault = {
    expr = unlockOptions laptop.config;
    expected = [];
  };
  testYubikeyUnlocksTheLaptopDisk = {
    expr = unlockOptions (enable laptop {fido2Unlock.enable = true;});
    expected = ["fido2-device=auto"];
  };
  # Secure Boot keys are made once and enrolled in the firmware, so an ephemeral root must keep them.
  testSecureBootKeysSurviveAReboot = {
    expr = lib.elem "/var/lib/sbctl" desktop.config.myConfig.security.impermanence.keptPaths;
    expected = true;
  };
  testTpmToolsAreOptional = {
    expr = map (config: config.security.tpm2.enable) [laptop.config (enable laptop {tpm2.enable = true;})];
    expected = [false true];
  };
}
