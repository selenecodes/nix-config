{
  inputs,
  lib,
  ...
}: let
  stack = ../../docker/stacks/bifrost;
  serviceName = "bifrost-compose";
  port = 4000;
  darwinRefreshInterval = 3600; # seconds

  topology = import ../../lib/ai/topology.nix;
  catalog = import ../../lib/ai {inherit lib;};
  baseSettings = lib.importJSON (stack + "/docker/bifrost/config.json");
  composeSettings = baseSettings // {providers = baseSettings.providers // catalog.bifrost.providers;};
  secretNames = lib.importJSON (stack + "/credentials.json");

  # Everything that differs between NixOS and nix-darwin lives here.
  platforms = {
    linux = {
      sopsModule = inputs.sops-nix.nixosModules.sops;
      docker = pkgs: "${pkgs.docker}/bin/docker";
      preStart = "";
      secretOptions.restartUnits = ["${serviceName}.service"];

      service = {
        start,
        user,
        ...
      }: {
        systemd.services.${serviceName} = {
          description = "Bifrost Compose gateway";
          wantedBy = ["multi-user.target"];
          requires = ["docker.service"];
          after = ["sysinit.target" "basic.target" "docker.service" "network-online.target" "sops-install-secrets.service"];
          wants = ["network-online.target"];
          # Start at boot without holding up multi-user.target (and so the login session).
          conflicts = ["shutdown.target"];
          before = ["shutdown.target"];
          unitConfig.DefaultDependencies = false;
          # Keep retrying transient daemon, credential and deployment failures.
          startLimitIntervalSec = 0;
          serviceConfig = {
            Type = "oneshot";
            User = user.name;
            RemainAfterExit = true;
            ExecStart = "${start}";
            TimeoutStartSec = "10min";
            Restart = "on-failure";
            RestartSec = "30s";
          };
        };
      };
    };

    darwin = {
      sopsModule = inputs.sops-nix.darwinModules.sops;
      docker = _: "/usr/local/bin/docker";
      preStart = "/usr/bin/open -g -a Docker";
      secretOptions = {};

      service = {
        start,
        home,
        ...
      }: {
        launchd.user.agents.${serviceName}.serviceConfig = {
          ProgramArguments = ["${start}"];
          RunAtLoad = true;
          StartInterval = darwinRefreshInterval;
          # Retry a failed launch (e.g. Docker Desktop still starting) instead of
          # waiting for the next hourly run.
          KeepAlive.SuccessfulExit = false;
          ThrottleInterval = 30;
          EnvironmentVariables.PATH = lib.concatStringsSep ":" [
            "/usr/local/bin"
            "/Applications/Docker.app/Contents/Resources/bin"
            "/usr/bin"
            "/bin"
            "/usr/sbin"
            "/sbin"
          ];
          StandardOutPath = "${home}/Library/Logs/${serviceName}.out.log";
          StandardErrorPath = "${home}/Library/Logs/${serviceName}.err.log";
        };
      };
    };
  };

  moduleFor = platform: {
    config,
    pkgs,
    ...
  }: let
    p = platforms.${platform};
    user = config.users.users.${config.myConfig.user.name};
    inherit (user) home;

    # Docker's host gateway follows the local machine across network changes.
    basaltAddress =
      if platform == "linux" && config.networking.hostName == topology.basalt.host
      then "host-gateway"
      else topology.gayming.address;

    bifrostConfig = pkgs.writeText "bifrost-compose-config.json" (builtins.toJSON composeSettings);

    # The system's sops module writes secrets under /run/secrets, never the store.
    secretPaths = map (name: config.sops.secrets.${name}.path) secretNames;

    start = pkgs.writeShellScript "start-${serviceName}" ''
      export HOME=${lib.escapeShellArg home}
      export BASALT_ADDRESS=${lib.escapeShellArg basaltAddress}
      export BIFROST_DOCKER=${lib.escapeShellArg (p.docker pkgs)}
      ${p.preStart}
      exec ${lib.getExe pkgs.python3} ${lib.escapeShellArgs ([
          "${stack}/start.py"
          "${stack}/compose.yml"
          "${bifrostConfig}"
          (toString port)
        ]
        ++ secretPaths)}
    '';
  in {
    imports = [p.sopsModule];

    config = lib.mkMerge [
      {
        sops = {
          defaultSopsFile = ../../secrets/bifrost.json;
          defaultSopsFormat = "json";
          age.keyFile = "${home}/.config/sops/age/keys.txt";
          age.sshKeyPaths = [];
          secrets = lib.genAttrs secretNames (_:
            {
              owner = user.name;
              mode = "0400";
            }
            // p.secretOptions);
        };
      }
      (p.service {inherit start user home;})
    ];
  };
in {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module = moduleFor "linux";
      };
      darwin = {
        targets = ["*"];
        module = moduleFor "darwin";
      };
    }
  ];
}
