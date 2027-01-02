{
  lib,
  self,
  nativeHosts,
}: let
  inherit (import ../../../../helpers/nixos-hosts.nix {inherit lib self;}) onBoth both;
in
  lib.optionalAttrs (nativeHosts self.nixosConfigurations != {}) {
    testCollectionStartsInComplainMode = {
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
    # The CIS preset turns this on. It would stop the desktop when profiles load.
    testLoadingProfilesStopsNoPrograms = {
      expr = onBoth (config: config.security.apparmor.killUnconfinedConfinables);
      expected = both false;
    };
    testOtherSecurityModulesStayActive = {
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
