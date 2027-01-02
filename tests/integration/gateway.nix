{lib}: let
  topology = import ../../lib/ai/topology.nix;
  inherit (import ../helpers/bifrost.nix {inherit lib;}) bifrostFor;
in {
  # This test tests the address that the Bifrost start script passes to the compose file to ensure
  # containers on gayming reach Basalt through the Docker host, and containers on the laptop through
  # the address of gayming.
  testGatewayResolvesGaymingLocallyAndRemotely = let
    startFor = host: (lib.last (bifrostFor host).config.contents).systemd.services.bifrost-compose.serviceConfig.ExecStart;
  in {
    expr = {
      local = lib.hasInfix "export BASALT_ADDRESS=host-gateway" (startFor "gayming");
      remote = lib.hasInfix "export BASALT_ADDRESS=${topology.gayming.address}" (startFor "rwslaptop");
      compose = lib.hasInfix "gayming:\${BASALT_ADDRESS:?" (builtins.readFile ../../docker/stacks/bifrost/compose.yml);
    };
    expected = {
      local = true;
      remote = true;
      compose = true;
    };
  };
}
