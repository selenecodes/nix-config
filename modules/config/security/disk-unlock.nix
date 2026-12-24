# Unlocking the encrypted disk with a YubiKey, and tools for the TPM.
#
# Both are off by default. A YubiKey has to be enrolled by hand first.
# See docs/security/secure-boot.md. The passphrase always keeps working.
_: {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module = {
          config,
          lib,
          pkgs,
          ...
        }: let
          cfg = config.myConfig.security;
          # The installer always gives the encrypted root disk this name.
          rootIsEncrypted = config.fileSystems."/".device == "/dev/mapper/cryptroot";
        in {
          options.myConfig.security = {
            fido2Unlock.enable = lib.mkEnableOption "unlocking the root disk with a FIDO2 security key";
            tpm2.enable = lib.mkEnableOption "tools to inspect the TPM and its boot measurements";
          };

          config = lib.mkMerge [
            (lib.mkIf cfg.fido2Unlock.enable {
              assertions = [
                {
                  assertion = rootIsEncrypted;
                  message = "myConfig.security.fido2Unlock needs an encrypted root disk named cryptroot. Reinstall with install.sh to get one.";
                }
              ];

              # ====================================
              # Disk
              # ====================================
              # Ask for an enrolled security key at boot. If there is none, or it is not plugged in
              # within 30 seconds, ask for the passphrase.
              # See: https://www.freedesktop.org/software/systemd/man/latest/crypttab.html
              boot.initrd.luks.devices = lib.mkIf rootIsEncrypted {
                cryptroot.crypttabExtraOpts = ["fido2-device=auto"];
              };
            })

            (lib.mkIf cfg.tpm2.enable {
              # ====================================
              # TPM
              # ====================================
              # Let only root and the tss group talk to the TPM, and set up its libraries.
              # This does not unlock the disk with the TPM.
              # See: https://wiki.nixos.org/wiki/TPM
              security.tpm2.enable = true;
              # Commands to read the TPM, such as `tpm2_pcrread` and `tpm2_eventlog`.
              # See: https://github.com/tpm2-software/tpm2-tools
              environment.systemPackages = [pkgs.tpm2-tools];
            })
          ];
        };
      };
    }
  ];
}
