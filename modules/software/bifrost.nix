{
  inputs,
  lib,
  ...
}: let
  stack = ../../docker/stacks/bifrost;
  serviceName = "bifrost-compose";
  port = 4000;
  darwinRefreshInterval = 3600; # seconds
  certPath = "certs/gitlab-at-rws-nl/git-rws-nl-mtls.pem"; # Relative to the service user's home.

  # These hosts run the stack in rootless Podman as a separate user, so nothing that runs
  # as the primary user can read its credentials. The other Linux hosts still use Docker.
  podmanHosts = ["gayming"];
  podmanUser = {
    name = "bifrost";
    home = "/var/lib/bifrost";
  };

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
        usesPodman,
        ...
      }: {
        systemd.services.${serviceName} = {
          description = "Bifrost Compose gateway";
          wantedBy = ["multi-user.target"];
          requires = lib.optional (!usesPodman) "docker.service";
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

      # Everything the separate user needs on top of the service above.
      podman = {
        config,
        pkgs,
        ...
      }: let
        inherit (podmanUser) name home;
        docker = "${pkgs.docker-client}/bin/docker";

        # The old containers restart with Docker and keep the port. Leave them running until
        # the new user has its credentials. This keeps the old data volume.
        retireDocker = pkgs.writeShellScript "retire-docker-${serviceName}" ''
          if [ -d ${home}/.azure ] && [ -f ${home}/${certPath} ]; then
            ${docker} compose --project-name nix-bifrost down
          fi
        '';

        # Frees the port when a rollback starts the Docker version again.
        stop = pkgs.writeShellScript "stop-${serviceName}" ''
          export HOME=${home}
          export DOCKER_HOST="unix:///run/user/$(${pkgs.coreutils}/bin/id -u)/podman/podman.sock"
          exec ${docker} compose --project-name nix-bifrost stop
        '';
      in {
        users = {
          users.${name} = {
            isSystemUser = true;
            group = name;
            inherit home;
            createHome = true;
            homeMode = "0700";
            autoSubUidGidRange = true;
            # Keeps the user's systemd running, which owns the Podman socket and health checks.
            linger = true;
          };
          groups.${name} = {};
        };

        systemd.services.${serviceName} = {
          # TODO: remove this once Docker is gone.
          wants = lib.optional config.virtualisation.docker.enable "docker.service";
          serviceConfig = {
            # The + runs only this script as root, because the new user has no access to Docker.
            ExecStartPre = lib.optional config.virtualisation.docker.enable "+${retireDocker}";
            ExecStop = "${stop}";
            TimeoutStopSec = "1min";
          };
        };

        environment.systemPackages = [
          # The primary user cannot see these containers, for example: bifrost-podman ps
          (pkgs.writeShellScriptBin "bifrost-podman" ''
            cd /
            exec /run/wrappers/bin/sudo --user=${name} --set-home \
              XDG_RUNTIME_DIR="/run/user/$(${pkgs.coreutils}/bin/id -u ${name})" \
              ${lib.getExe config.virtualisation.podman.package} --remote "$@"
          '')
        ];
      };
    };

    darwin = {
      sopsModule = inputs.sops-nix.darwinModules.sops;
      podman = _: {};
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
    primaryUser = config.users.users.${config.myConfig.user.name};
    usesPodman = platform == "linux" && lib.elem config.networking.hostName podmanHosts;
    user =
      if usesPodman
      then podmanUser
      else primaryUser;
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
      ${lib.optionalString usesPodman ''
        # Docker Compose talks to Podman, which runs in the service user's own session.
        export XDG_RUNTIME_DIR="/run/user/$(${pkgs.coreutils}/bin/id -u)"
        export DOCKER_HOST="unix://$XDG_RUNTIME_DIR/podman/podman.sock"
        export BIFROST_PODMAN=${lib.getExe config.virtualisation.podman.package}
      ''}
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
          age.keyFile = "${primaryUser.home}/.config/sops/age/keys.txt";
          age.sshKeyPaths = [];
          secrets = lib.genAttrs secretNames (_:
            {
              owner = user.name;
              mode = "0400";
            }
            // p.secretOptions);
        };
      }
      (lib.mkIf usesPodman (p.podman {inherit config pkgs;}))
      (p.service {inherit start user home usesPodman;})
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
