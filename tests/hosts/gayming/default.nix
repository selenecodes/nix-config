{
  forHosts,
  lib,
}:
forHosts ["gayming"] ({config, ...}: {
  # This test tests global firewall openings to ensure global rules cannot bypass interface
  # restrictions.
  testNothingIsOpenToEveryNetwork = {
    expr = lib.getAttrs ["allowedTCPPorts" "allowedTCPPortRanges" "allowedUDPPorts" "allowedUDPPortRanges"] config.networking.firewall;
    expected = {
      allowedTCPPorts = [];
      allowedTCPPortRanges = [];
      allowedUDPPorts = [];
      allowedUDPPortRanges = [];
    };
  };
  # This test tests gaming host cache overrides to ensure CUDA cache settings survive shared
  # defaults.
  testGaymingKeepsExtraSettings = {
    expr = let
      settings = config.nix.settings;
    in
      settings.auto-optimise-store
      && lib.elem "https://cache.nixos-cuda.org" settings.substituters
      && lib.elem "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M=" settings.trusted-public-keys;
    expected = true;
  };
})
