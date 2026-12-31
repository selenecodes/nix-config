{
  lib,
  gayming,
}: let
  inherit (gayming) config;
  inherit (config.systemd) services;
in {
  testNothingIsOpenToEveryNetwork = {
    expr = lib.getAttrs ["allowedTCPPorts" "allowedTCPPortRanges" "allowedUDPPorts" "allowedUDPPortRanges"] config.networking.firewall;
    expected = {
      allowedTCPPorts = [];
      allowedTCPPortRanges = [];
      allowedUDPPorts = [];
      allowedUDPPortRanges = [];
    };
  };
  testGaymingKeepsExtraSettings = {
    expr = let
      inherit (config.nix) settings;
    in
      settings.auto-optimise-store
      && lib.elem "https://cache.nixos-cuda.org" settings.substituters
      && lib.elem "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M=" settings.trusted-public-keys;
    expected = true;
  };
  testDesktopDoesNotWaitForNetwork = {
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
}
