{
  lib,
  self,
  nativeHosts,
}: let
  inherit (import ../../../helpers/nixos-hosts.nix {inherit lib self;}) hosts both;
in
  {
    nixos = lib.mapAttrs (_: host: {
      # This test tests the Docker option of each NixOS host to ensure the containers of Bifrost and
      # Basalt can run.
      testDockerIsEnabledOnNixosHosts = {
        expr = host.config.virtualisation.docker.enable;
        expected = true;
      };
    }) (nativeHosts self.nixosConfigurations);
  }
  // lib.optionalAttrs (nativeHosts self.nixosConfigurations != {}) {
    # This test tests the programs that the Docker service can find to ensure Docker can load its
    # AppArmor profile for containers.
    testDockerServiceCanFindAppArmorParser = {
      expr =
        lib.mapAttrs (_: host:
          lib.elem host.pkgs.apparmor-parser host.config.systemd.services.docker.path)
        hosts;
      expected = both true;
    };
  }
