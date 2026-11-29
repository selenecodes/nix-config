{lib, ...}: let
  composeSettings = import ../../lib/ai/bifrost-compose.nix {inherit lib;};
  secretNames = ["BIFROST_ADMIN_PASSWORD" "SIGRID_MCP_TOKEN" "GITLAB_PAT"];
  moduleFor = platform: {
    config,
    pkgs,
    ...
  }: let
    username =
      if platform == "darwin"
      then config.system.primaryUser
      else config.myConfig.user.name;
    user = config.users.users.${username};
    inherit (user) home;
    stack = ../../services/bifrost;
    bifrostConfig = pkgs.writeText "bifrost-compose-config.json" (builtins.toJSON composeSettings);
    # The system's sops module writes secrets under /run/secrets, never the store.
    secrets = map (name: config.sops.secrets.${name}.path) secretNames;
    docker =
      if platform == "darwin"
      then "/usr/local/bin/docker"
      else "${pkgs.docker}/bin/docker";
    start = pkgs.writeShellScript "start-bifrost-compose" ''
      export HOME=${lib.escapeShellArg home}
      export BIFROST_DOCKER=${lib.escapeShellArg docker}
      ${lib.optionalString (platform == "darwin") "/usr/bin/open -a Docker"}
      exec ${pkgs.python3}/bin/python3 ${../../services/bifrost/start.py} \
        ${lib.escapeShellArg "${stack}/compose.yml"} \
        ${lib.escapeShellArg "${bifrostConfig}"} \
        4000 ${lib.escapeShellArgs secrets}
    '';
  in
    if platform == "darwin"
    then {
      launchd.user.agents.bifrost-compose = {
        serviceConfig = {
          ProgramArguments = ["${start}"];
          RunAtLoad = true;
          StartInterval = 3600;
          EnvironmentVariables = {
            PATH = lib.concatStringsSep ":" [
              "/usr/local/bin"
              "/Applications/Docker.app/Contents/Resources/bin"
              "/usr/bin"
              "/bin"
              "/usr/sbin"
              "/sbin"
            ];
          };
          StandardOutPath = "${home}/Library/Logs/bifrost-compose.out.log";
          StandardErrorPath = "${home}/Library/Logs/bifrost-compose.err.log";
        };
      };
    }
    else {
      systemd.services.bifrost-compose = {
        description = "Bifrost Compose gateway";
        wantedBy = ["multi-user.target"];
        requires = ["docker.service"];
        after = ["docker.service" "network-online.target" "sops-install-secrets.service"];
        wants = ["network-online.target"];
        serviceConfig = {
          Type = "oneshot";
          User = user.name;
          RemainAfterExit = true;
          ExecStart = "${start}";
          TimeoutStartSec = "10min";
        };
      };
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
