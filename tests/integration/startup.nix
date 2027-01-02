{
  lib,
  self,
  nativeHosts,
}:
lib.mapAttrs (_: host: {
  testDesktopDoesNotWaitForNetwork = let
    inherit (host.config.systemd) services;
  in {
    expr = {
      dockerBlocksBoot = builtins.elem "multi-user.target" services.docker.wantedBy;
      tailscaleWaits = lib.intersectLists services.tailscaled.after ["NetworkManager-wait-online.service" "network-online.target"];
      backgroundWaits =
        lib.all (service:
          builtins.elem "network-online.target" service.after
          && builtins.elem "docker.service" service.requires
          && service.unitConfig.DefaultDependencies == false)
        [services.bifrost-compose services.basalt-prepare];
    };
    expected = {
      dockerBlocksBoot = false;
      tailscaleWaits = [];
      backgroundWaits = true;
    };
  };
}) (lib.filterAttrs (name: _: name == "gayming") (nativeHosts self.nixosConfigurations))
