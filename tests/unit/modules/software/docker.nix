{
  lib,
  self,
  nativeHosts,
}: let
  inherit (import ../../../helpers/nixos-hosts.nix {inherit lib self;}) hosts both;
in
  {
    nixos = lib.mapAttrs (_: host: {
      testDockerEnabled = {
        expr = host.config.virtualisation.docker.enable;
        expected = true;
      };
    }) (nativeHosts self.nixosConfigurations);
  }
  // lib.optionalAttrs (nativeHosts self.nixosConfigurations != {}) {
    testDockerCanFindAppArmorParser = {
      expr =
        lib.mapAttrs (_: host:
          lib.elem host.pkgs.apparmor-parser host.config.systemd.services.docker.path)
        hosts;
      expected = both true;
    };
  }
