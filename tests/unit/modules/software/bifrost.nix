{
  lib,
  self,
  nativeHosts,
}: let
  catalog = import ../../../../lib/ai {inherit lib;};
  inherit (import ../../../helpers/bifrost.nix {inherit lib;}) bifrostFor;
  bifrostModule = bifrostFor "gayming";
  bifrostUserTestsForHost = platform: host: let
    username = "bifrost-test";
    home =
      if platform == "darwin"
      then "/Users/${username}"
      else "/srv/${username}";
    renamedHost = host.extendModules {
      modules = [
        ({lib, ...}: {
          myConfig.user.name = lib.mkForce username;
          users.users.${username}.home = home;
        })
      ];
    };
  in {
    # This test tests a host where the user has another name and home directory to ensure the key, the
    # secrets and the service follow the configured user instead of a fixed name.
    testBifrostFollowsConfiguredUser = {
      expr = let
        inherit (renamedHost) config;
      in {
        keyFile = config.sops.age.keyFile;
        owners = lib.unique (map (secret: secret.owner) (builtins.attrValues config.sops.secrets));
        runtime =
          if platform == "darwin"
          then config.launchd.user.agents.bifrost-compose.serviceConfig.StandardOutPath
          else config.systemd.services.bifrost-compose.serviceConfig.User;
      };
      expected = {
        keyFile = "${home}/.config/sops/age/keys.txt";
        owners = [username];
        runtime =
          if platform == "darwin"
          then "${home}/Library/Logs/bifrost-compose.out.log"
          else username;
      };
    };
  };
in {
  # This test tests the text of the Bifrost start script to ensure the provider from the Nix catalog
  # reaches the deployed gateway.
  testBifrostStartScriptContainsBasaltProvider = {
    expr = lib.hasInfix (builtins.toJSON catalog.bifrost.providers.basalt) (lib.last bifrostModule.config.contents).systemd.services.bifrost-compose.serviceConfig.ExecStart;
    expected = true;
  };
  # This test tests the text of the Bifrost start script to ensure the routing rules from the JSON
  # configuration reach the deployed gateway.
  testBifrostStartScriptContainsSubagentRoute = {
    expr = lib.hasInfix (builtins.toJSON (lib.importJSON ../../../../docker/stacks/bifrost/docker/bifrost/config.json).governance.routing_rules) (lib.last bifrostModule.config.contents).systemd.services.bifrost-compose.serviceConfig.ExecStart;
    expected = true;
  };
  nixos = lib.mapAttrs (_: host:
    {
      # This test tests the Bifrost service and the secrets of each NixOS host to ensure it runs as
      # the normal user, needs Docker and has exactly the expected secrets.
      testBifrostServiceUsesPrimaryUserDockerAndSecrets = {
        expr = {
          user = host.config.systemd.services.bifrost-compose.serviceConfig.User;
          docker = host.config.systemd.services.bifrost-compose.requires;
          secrets = builtins.attrNames host.config.sops.secrets;
        };
        expected = {
          user = "selene";
          docker = ["docker.service"];
          secrets = ["BIFROST_ADMIN_PASSWORD" "GITLAB_PAT" "SIGRID_MCP_TOKEN"];
        };
      };
      # This test tests the restart settings of the Bifrost service to ensure it recovers by itself
      # after a failed start.
      testBifrostServiceRetriesEveryThirtySecondsWithoutLimit = {
        expr = let
          service = host.config.systemd.services.bifrost-compose;
        in {
          restart = service.serviceConfig.Restart;
          delay = service.serviceConfig.RestartSec;
          limit = service.startLimitIntervalSec;
          remainActive = service.serviceConfig.RemainAfterExit;
        };
        expected = {
          restart = "on-failure";
          delay = "30s";
          limit = 0;
          remainActive = true;
        };
      };
    }
    // bifrostUserTestsForHost "linux" host) (nativeHosts self.nixosConfigurations);
  darwin = lib.mapAttrs (_: host:
    {
      # This test tests the Bifrost launch agent and the secrets of each nix-darwin host to ensure it
      # starts without help, recovers from a failure and has exactly the expected secrets.
      testBifrostAgentStartsAtLoginAndRetriesOnFailure = {
        expr = {
          runAtLoad = host.config.launchd.user.agents.bifrost-compose.serviceConfig.RunAtLoad;
          retryOnFailure = !host.config.launchd.user.agents.bifrost-compose.serviceConfig.KeepAlive.SuccessfulExit;
          secrets = builtins.attrNames host.config.sops.secrets;
        };
        expected = {
          runAtLoad = true;
          retryOnFailure = true;
          secrets = ["BIFROST_ADMIN_PASSWORD" "GITLAB_PAT" "SIGRID_MCP_TOKEN"];
        };
      };
    }
    // bifrostUserTestsForHost "darwin" host) (nativeHosts self.darwinConfigurations);
}
