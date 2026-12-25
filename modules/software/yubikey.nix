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
          cfg = config.myConfig.security.yubikey.pam;
          useKey = service:
            lib.mkIf (lib.elem service cfg.services) {
              u2f = {
                enable = true;
                inherit (cfg) control;
              };
            };
          # The first field identifies the key.
          distinctKeys = lib.unique (map (credential: lib.head (lib.splitString "," credential)) cfg.credentials);
        in {
          # How to enroll keys and turn this on: docs/security/yubikey.md
          options.myConfig.security.yubikey.pam = {
            services = lib.mkOption {
              type = lib.types.listOf (lib.types.enum ["sudo" "polkit" "login" "lockscreen"]);
              default = [];
              description = "Where to use the key. login covers the greeter and text consoles, lockscreen the Caelestia lock screen.";
            };
            control = lib.mkOption {
              type = lib.types.enum ["sufficient" "required"];
              default = "sufficient";
              description = "sufficient: the key or the password. required: the key and the password.";
            };
            credentials = lib.mkOption {
              # The touch is always required, so a program cannot use a key that stays plugged in.
              type = lib.types.listOf (lib.types.strMatching "[A-Za-z0-9+/=]+,[A-Za-z0-9+/=]+,(es256|eddsa|rs256),[+]presence([+]verification)?([+]pin)?");
              default = [];
              description = "Output of pamu2fcfg for each key, without the user name.";
            };
          };

          config = {
            assertions = [
              {
                assertion = cfg.services != [] -> cfg.credentials != [];
                message = "myConfig.security.yubikey.pam.services needs at least one enrolled key in credentials.";
              }
              {
                assertion = cfg.services != [] && cfg.control == "required" -> lib.length distinctKeys >= 2;
                message = "myConfig.security.yubikey.pam.control = \"required\" needs two different keys in credentials: one to use and one as backup.";
              }
            ];

            services.udev.packages = [pkgs.yubikey-personalization];

            environment = {
              systemPackages = with pkgs; [
                # Has pamu2fcfg, which enrolls a key for sudo and login.
                pam_u2f
                yubikey-manager
                yubioath-flutter
                yubikey-touch-detector
              ];
              etc."u2f-mappings" = lib.mkIf (cfg.services != []) {
                text = "${config.myConfig.user.name}:${lib.concatStringsSep ":" cfg.credentials}\n";
              };
            };

            security.pam = {
              # security.pam.u2f.enable stays off, because it adds the key to every PAM service.
              u2f.settings = lib.mkIf (cfg.services != []) {
                # Only root can change which keys count. The default file is in the home directory,
                # where any program of the user could add a key.
                # See: https://developers.yubico.com/pam-u2f/Manuals/pam_u2f.8.html
                authfile = "/etc/u2f-mappings";
                # The name a key is enrolled under. The default contains the host name, so each host
                # would need its own enrollment.
                # See: https://developers.yubico.com/pam-u2f/Manuals/pam_u2f.8.html
                origin = "pam://nix-config";
                # Must match the origin.
                # See: https://developers.yubico.com/pam-u2f/Manuals/pam_u2f.8.html
                appid = "pam://nix-config";
                # Say that the key is waiting for a touch.
                # See: https://developers.yubico.com/pam-u2f/Manuals/pam_u2f.8.html
                cue = true;
              };
              services = {
                sudo = useKey "sudo";
                polkit-1 = useKey "polkit";
                # The greeter (greetd) includes the rules of login.
                login = useKey "login";
              };
            };
          };
        };
      };
    }
  ];
}
