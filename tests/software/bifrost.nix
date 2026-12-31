{
  lib,
  forHosts,
}: let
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
    # This test tests gateway user overrides to ensure a renamed account retains access to its
    # secrets and runtime.
    testBifrostUsesConfiguredUser = {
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
in
  forHosts "all" ({
    host,
    darwin,
    ...
  }:
    bifrostUserTestsForHost (
      if darwin
      then "darwin"
      else "linux"
    )
    host
    // (
      if darwin
      then {
        # This test tests launchd retry policy to ensure temporary failures at login do not leave
        # the gateway offline.
        testBifrostLaunchAgentRetriesFailedStartsWithSecrets = {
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
      else {
        # This test tests systemd dependencies to ensure the gateway starts with the correct
        # credentials after Docker.
        testBifrostRequiresDockerAndUserSecrets = {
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
        # This test tests failure backoff to ensure a daemon outage cannot exhaust startup
        # retries.
        testBifrostRetriesOnFailure = {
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
    ))
