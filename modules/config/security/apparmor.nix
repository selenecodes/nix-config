# AppArmor profiles from apparmor.d, packaged for NixOS by security.nix.
#
# The package and the module are used exactly as security.nix ships them. Only host settings
# belong here. Everything starts in complain mode, which logs instead of blocking, except
# for the explicit deny rules in a profile.
# See: https://github.com/Yunor743/security.nix/blob/main/docs/apparmor.md
{inputs, ...}: {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module = {
          imports = [inputs.security-nix.nixosModules.apparmor];

          security = {
            apparmor-d = {
              enable = true;
              mode = "complain";
              # Enforce one at a time, after checking its log. For example:
              # profiles.signal-desktop = "enforce";
            };

            # The CIS preset stops every running program that gained a profile. With profiles for
            # the desktop and system services, that would end the session during a switch.
            apparmor.killUnconfinedConfinables = false;
          };
        };
      };
    }
  ];
}
