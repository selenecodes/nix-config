{lib}: let
  catalog = import ../../../../lib/ai {inherit lib;};
  inherit (import ../../../helpers/bifrost.nix {inherit lib;}) bifrostFor;
  bifrostModule = bifrostFor "gayming";
in {
  testBifrostDeploymentIncludesBasalt = {
    expr = lib.hasInfix (builtins.toJSON catalog.bifrost.providers.basalt) (lib.last bifrostModule.config.contents).systemd.services.bifrost-compose.serviceConfig.ExecStart;
    expected = true;
  };
  testBifrostDeploymentIncludesSubagentRoute = {
    expr = lib.hasInfix (builtins.toJSON (lib.importJSON ../../../../docker/stacks/bifrost/docker/bifrost/config.json).governance.routing_rules) (lib.last bifrostModule.config.contents).systemd.services.bifrost-compose.serviceConfig.ExecStart;
    expected = true;
  };
}
