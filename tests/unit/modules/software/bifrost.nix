{
  lib,
  nixosHosts,
  darwinHosts,
}: let
  catalog = import ../../../../lib/ai {inherit lib;};
  topology = import ../../../../lib/ai/topology.nix;
  bifrostFeature =
    builtins.head
    (import ../../../../modules/software/bifrost.nix {
      inherit lib;
      inputs = {};
    }).repository.features;
  bifrostFor = hostName:
    bifrostFeature.nixos.module {
      config = {
        networking = {inherit hostName;};
        myConfig.user.name = "test";
        users.users.test = {
          name = "test";
          home = "/home/test";
        };
        sops.secrets = lib.genAttrs ["BIFROST_ADMIN_PASSWORD" "GITLAB_PAT" "SIGRID_MCP_TOKEN"] (name: {path = "/run/secrets/${name}";});
      };
      pkgs = {
        docker = "/pkgs/docker";
        writeText = _: text: text;
        python3 = {
          type = "derivation";
          outPath = "/pkgs/python3";
          name = "python3";
          meta.mainProgram = "python3";
        };
        writeShellScript = _: text: text;
      };
    };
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
in {
  testBifrostDeploymentIncludesBasalt = {
    expr = lib.hasInfix (builtins.toJSON catalog.bifrost.providers.basalt) (lib.last bifrostModule.config.contents).systemd.services.bifrost-compose.serviceConfig.ExecStart;
    expected = true;
  };
  testBifrostDeploymentIncludesSubagentRoute = {
    expr = lib.hasInfix (builtins.toJSON (lib.importJSON ../../../../docker/stacks/bifrost/docker/bifrost/config.json).governance.routing_rules) (lib.last bifrostModule.config.contents).systemd.services.bifrost-compose.serviceConfig.ExecStart;
    expected = true;
  };
  testEgressProxyResolvesGayming = let
    startFor = host: (lib.last (bifrostFor host).config.contents).systemd.services.bifrost-compose.serviceConfig.ExecStart;
  in {
    expr = {
      local = lib.hasInfix "export BASALT_ADDRESS=host-gateway" (startFor "gayming");
      remote = lib.hasInfix "export BASALT_ADDRESS=${topology.gayming.address}" (startFor "rwslaptop");
      compose = lib.hasInfix "gayming:\${BASALT_ADDRESS:?" (builtins.readFile ../../../../docker/stacks/bifrost/compose.yml);
    };
    expected = {
      local = true;
      remote = true;
      compose = true;
    };
  };
  nixos =
    lib.mapAttrs (_: host:
      {
        testBifrostService = {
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
      // bifrostUserTestsForHost "linux" host)
    nixosHosts;
  darwin =
    lib.mapAttrs (_: host:
      {
        testBifrostAgent = {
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
      // bifrostUserTestsForHost "darwin" host)
    darwinHosts;
}
