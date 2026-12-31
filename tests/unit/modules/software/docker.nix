{
  lib,
  self,
  nativeHosts,
}: let
  inherit (import ../../../helpers/nixos-hosts.nix {inherit lib self;}) hosts both;
in
  lib.optionalAttrs (nativeHosts self.nixosConfigurations != {}) {
    testDockerCanFindAppArmorParser = {
      expr =
        lib.mapAttrs (_: host:
          lib.elem host.pkgs.apparmor-parser host.config.systemd.services.docker.path)
        hosts;
      expected = both true;
    };
  }
