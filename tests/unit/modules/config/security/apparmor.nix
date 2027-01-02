{
  lib,
  self,
  nativeHosts,
}: let
  inherit (import ../../../../helpers/nixos-hosts.nix {inherit lib self;}) onBoth both;
in
  lib.optionalAttrs (nativeHosts self.nixosConfigurations != {}) {
    # This test tests the apparmor.d settings of both NixOS hosts to ensure the profiles are loaded
    # but only log, until someone chooses to enforce one.
    testAppArmorProfilesStartInComplainMode = {
      expr = onBoth (config: {
        inherit (config.security.apparmor-d) enable mode profiles;
        apparmor = config.security.apparmor.enable;
      });
      expected = both {
        enable = true;
        mode = "complain";
        profiles = {};
        apparmor = true;
      };
    };
    # This test tests the option that stops programs without a profile, which the CIS preset turns on
    # to ensure loading the profiles does not stop the desktop.
    testLoadingAppArmorProfilesDoesNotStopPrograms = {
      expr = onBoth (config: config.security.apparmor.killUnconfinedConfinables);
      expected = both false;
    };
    # This test tests the list of Linux security modules on both NixOS hosts to ensure AppArmor does
    # not replace the others and BPF stays last, as Nixpkgs requires in
    # nixos/modules/security/default.nix.
    testAppArmorKeepsOtherSecurityModulesActive = {
      # BPF has to be last. See nixos/modules/security/default.nix in nixpkgs.
      expr = onBoth (config: {
        others = lib.subtractLists config.security.lsm ["landlock" "yama" "apparmor" "bpf"];
        last = lib.last config.security.lsm;
      });
      expected = both {
        others = [];
        last = "bpf";
      };
    };
  }
