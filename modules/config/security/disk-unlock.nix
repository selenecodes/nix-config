# Unlocking the laptop's encrypted disk with a YubiKey, and tools for the TPM.
#
# Both are off by default. A YubiKey has to be enrolled by hand first.
# See docs/security/secure-boot.md. The passphrase always keeps working.
#
# gayming already unlocks with a YubiKey. That is set in its hardware-configuration.nix.
_: {
  repository.features = [
    {
      nixos = {
        targets = ["rwslaptop"];
        module = {
          config,
          lib,
          ...
        }: {
          options.myConfig.security.fido2Unlock.enable = lib.mkEnableOption "unlocking the root disk with a FIDO2 security key";

          # Ask for an enrolled security key at boot. If there is none, or it is not plugged in
          # within 30 seconds, ask for the passphrase.
          # See: https://www.freedesktop.org/software/systemd/man/latest/crypttab.html
          config.boot.initrd.luks.devices.cryptroot.crypttabExtraOpts =
            lib.mkIf config.myConfig.security.fido2Unlock.enable ["fido2-device=auto"];
        };
      };
    }
    {
      nixos = {
        targets = ["*"];
        module = {
          config,
          lib,
          pkgs,
          ...
        }: {
          options.myConfig.security.tpm2.enable = lib.mkEnableOption "tools to inspect the TPM and its boot measurements";

          config = lib.mkIf config.myConfig.security.tpm2.enable {
            # Let only root and the tss group talk to the TPM, and set up its libraries.
            # This does not unlock the disk with the TPM.
            # See: https://wiki.nixos.org/wiki/TPM
            security.tpm2.enable = true;
            # Commands to read the TPM, such as `tpm2_pcrread` and `tpm2_eventlog`.
            # See: https://github.com/tpm2-software/tpm2-tools
            environment.systemPackages = [pkgs.tpm2-tools];
          };
        };
      };
    }
  ];
}
