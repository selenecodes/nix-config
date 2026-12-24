# Secure Boot: the firmware only starts boot files that are signed with our own key.
#
# Off by default, because it needs keys and firmware settings that Nix cannot make.
# Follow docs/security/secure-boot.md before turning it on.
{inputs, ...}: {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module = {
          config,
          lib,
          pkgs,
          ...
        }: {
          imports = [inputs.lanzaboote.nixosModules.lanzaboote];

          options.myConfig.security.secureBoot.enable = lib.mkEnableOption "signed boot files for Secure Boot";

          config = lib.mkIf config.myConfig.security.secureBoot.enable {
            # ====================================
            # Boot loader
            # ====================================
            boot = {
              # Lanzaboote installs systemd-boot itself, with signatures. The normal module would
              # replace that with unsigned files. Its other settings, such as configurationLimit,
              # still apply. The Memtest86+ menu entry does not, because it is not signed.
              # See: https://nix-community.github.io/lanzaboote/getting-started/prepare-your-system.html
              loader.systemd-boot.enable = lib.mkForce false;

              lanzaboote = {
                # Sign the boot menu and every NixOS version in it on each rebuild.
                # See: https://github.com/nix-community/lanzaboote
                enable = true;
                # Where `sbctl create-keys` puts the keys. Only root can read them.
                # See: https://github.com/Foxboron/sbctl/blob/0.18/docs/sbctl.conf.5.txt
                pkiBundle = "/var/lib/sbctl";
                # Stops editing the kernel command line from the boot menu, which would get around
                # the signature on it.
                # See: https://www.freedesktop.org/software/systemd/man/latest/loader.conf.html
                settings.editor = false;
              };
            };

            # ====================================
            # Tools
            # ====================================
            # Makes and enrols the keys, and checks the signatures.
            # See: https://github.com/Foxboron/sbctl
            environment.systemPackages = [pkgs.sbctl];

            warnings = lib.optional (config.boot.initrd.luks.devices == {}) ''
              Secure Boot is on, but the disk of ${config.networking.hostName} is not encrypted. Anyone who can
              reach the disk can copy the signing key or change the system. See docs/security/secure-boot.md.
            '';
          };
        };
      };
    }
  ];
}
