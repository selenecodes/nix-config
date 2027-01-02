{
  lib,
  self,
  nativeHosts,
}:
lib.mapAttrs (_: host: {
  # This test tests the order of Docker, Tailscale, Bifrost and Basalt during the boot of gayming to
  # ensure the desktop appears without waiting for the network, while the background services still
  # do.
  testGaymingBootDoesNotWaitForNetworkServices = let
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
