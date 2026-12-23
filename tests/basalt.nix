{lib}: let
  catalog = import ../lib/ai {inherit lib;};
  feature = builtins.head (import ../modules/software/basalt.nix {inherit lib;}).repository.features;
  pkgs =
    (lib.genAttrs ["docker" "coreutils" "curl" "bash" "socat" "systemd" "jq"] (name: "/pkgs/${name}"))
    // {
      fetchFromGitHub = _: "/basalt-source";
      writeShellScript = _: text: text;
      writeText = _: text: text;
      writeShellScriptBin = name: text: {inherit name text;};
    };
  module = feature.nixos.module {
    inherit pkgs;
    config.myConfig.user.name = "test";
  };
  container = module.virtualisation.oci-containers.containers.basalt;
  services = module.systemd.services;
  model = catalog.basalt.activeModel;
  config = builtins.fromJSON (lib.removeSuffix ":/data/basalt_config.json:ro" (lib.last container.volumes));
  bifrostFeature =
    builtins.head
    (import ../modules/software/bifrost.nix {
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
      pkgs =
        pkgs
        // {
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
in {
  testOnlyGaymingHostsBasalt = {
    expr = feature.nixos.targets;
    expected = ["gayming"];
  };
  testServingConfigMatchesCatalog = {
    expr = config;
    expected = {
      version = 2;
      models = [
        {
          model = "/models/${model.basalt.file}";
          alias = model.name;
          max-context = 1048576;
        }
      ];
      server = {
        port = 8000;
        allowed-host = ["gayming"];
      };
    };
  };
  testSocketOwnsPublicPort = {
    expr = {
      socket = module.systemd.sockets.basalt.socketConfig.ListenStream;
      inherit (container) ports autoStart;
    };
    expected = {
      socket = 8000;
      ports = ["127.0.0.1:8001:8000"];
      autoStart = false;
    };
  };
  testPreparationRequiredBeforeInference = {
    expr = {
      container = services.docker-basalt.requires;
      proxy = services.basalt.requires;
    };
    expected = {
      container = ["basalt-prepare.service"];
      proxy = ["docker-basalt.service"];
    };
  };
  testPreparationChecksRuntimeMounts = {
    expr =
      lib.all (arg: lib.hasInfix arg services.basalt-prepare.serviceConfig.ExecStartPost)
      (container.volumes ++ [container.image "--user=0:0" "/models/${model.basalt.file}"]);
    expected = true;
  };
  testProxyWaitsForLoadedModel = {
    expr = lib.hasInfix ".loaded == true and .loading == false" services.basalt.serviceConfig.ExecStartPre;
    expected = true;
  };
  testModelDownloadIsPinnedAndVerified = {
    expr = lib.all (text: lib.hasInfix text services.basalt-prepare.script) [
      "/resolve/${model.basalt.revision}/${model.basalt.file}"
      model.basalt.sha256
      "sha256sum --check"
      "--continue-at -"
      "--connect-timeout 30"
      "--speed-limit 1024 --speed-time 120"
      "/bin/mv"
      "BASALT_MODELS=museglimmer"
      "CUDA_TAG=13.0.2"
    ];
    expected = true;
  };
  testServingMemoryAndReasoningSettings = {
    expr = {
      args = container.cmd;
      efforts = model.reasoningEfforts;
    };
    expected = {
      args = ["--kv" "int8" "--max-running" "16" "--vram-reserve-mib" "4608"];
      efforts = ["xhigh" "high" "medium" "low"];
    };
  };
  testIdleShutdownRetained = {
    expr = {
      inherit (services.basalt.serviceConfig) ExecStart ExecStopPost;
    };
    expected = {
      ExecStart = "/pkgs/systemd/lib/systemd/systemd-socket-proxyd --exit-idle-time=15min 127.0.0.1:8001";
      ExecStopPost = "/pkgs/systemd/bin/systemctl stop --no-block docker-basalt.service";
    };
  };
  testManualStartUsesIdleProxyAndStopDisablesListener = {
    expr = module.environment.systemPackages;
    expected = [
      {
        name = "basalt-start";
        text = "exec /run/wrappers/bin/sudo -n /pkgs/systemd/bin/systemctl start basalt.socket basalt.service";
      }
      {
        name = "basalt-stop";
        text = "exec /run/wrappers/bin/sudo -n /pkgs/systemd/bin/systemctl stop basalt.socket docker-basalt.service";
      }
    ];
  };
  testManualControlsHaveScopedPasswordlessPermissions = {
    expr = module.security.sudo.extraRules;
    expected = [
      {
        users = ["test"];
        commands = map (action: {
          command = "/pkgs/systemd/bin/systemctl ${action}";
          options = ["NOPASSWD"];
        }) ["start basalt.socket basalt.service" "stop basalt.socket docker-basalt.service"];
      }
    ];
  };
  testDesktopLoginStopsBasaltEverySession = {
    expr = module.systemd.user.services.basalt-desktop-stop;
    expected = {
      description = "Stop Basalt when logging into the desktop";
      wantedBy = ["graphical-session.target"];
      before = ["graphical-session.target"];
      partOf = ["graphical-session.target"];
      unitConfig.ConditionUser = "test";
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "/run/wrappers/bin/sudo -n /pkgs/systemd/bin/systemctl stop basalt.socket docker-basalt.service";
      };
    };
  };
  testStoppingSocketTerminatesAcceptedConnections = {
    expr = services.basalt.partOf;
    expected = ["basalt.socket"];
  };
  testBifrostUsesOpenAICompatibleBasalt = {
    expr = {
      url = catalog.bifrost.providers.basalt.network_config.base_url;
      base = catalog.bifrost.providers.basalt.custom_provider_config.base_provider_type;
      inherit (builtins.head catalog.bifrost.providers.basalt.keys) models;
    };
    expected = {
      url = "http://gayming:8000";
      base = "openai";
      models = ["muse-glimmer-1.5:30b"];
    };
  };
  testBifrostDeploymentIncludesBasalt = {
    expr = lib.hasInfix (builtins.toJSON catalog.bifrost.providers.basalt) (lib.last bifrostModule.config.contents).systemd.services.bifrost-compose.serviceConfig.ExecStart;
    expected = true;
  };
  testBifrostDeploymentIncludesSubagentRoute = {
    expr = lib.hasInfix (builtins.toJSON (lib.importJSON ../docker/stacks/bifrost/docker/bifrost/config.json).governance.routing_rules) (lib.last bifrostModule.config.contents).systemd.services.bifrost-compose.serviceConfig.ExecStart;
    expected = true;
  };
  testEgressProxyResolvesGayming = let
    startFor = host: (lib.last (bifrostFor host).config.contents).systemd.services.bifrost-compose.serviceConfig.ExecStart;
  in {
    expr = {
      local = lib.hasInfix "export BASALT_ADDRESS=host-gateway" (startFor "gayming");
      compose = lib.hasInfix "gayming:\${BASALT_ADDRESS:?" (builtins.readFile ../docker/stacks/bifrost/compose.yml);
    };
    expected = {
      local = true;
      compose = true;
    };
  };
  testOtherHostsSkipBasalt = let
    start = (lib.last (bifrostFor "rwslaptop").config.contents).systemd.services.bifrost-compose.serviceConfig.ExecStart;
    route = {
      targets = [
        {
          provider = "azure";
          model = "gpt-6-luna";
          weight = 1.0;
        }
      ];
      fallbacks = [];
    };
    rule = builtins.head (lib.importJSON ../docker/stacks/bifrost/docker/bifrost/config.json).governance.routing_rules;
  in {
    expr = {
      luna = lib.hasInfix (builtins.toJSON [(rule // route)]) start;
      basalt = lib.hasInfix ''"basalt"'' start;
    };
    expected = {
      luna = true;
      basalt = false;
    };
  };
}
