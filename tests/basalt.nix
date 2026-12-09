{lib}: let
  catalog = import ../lib/ai {inherit lib;};
  feature = builtins.head (import ../modules/software/basalt.nix {inherit lib;}).repository.features;
  pkgs =
    (lib.genAttrs ["docker" "coreutils" "curl" "bash" "socat" "systemd" "jq"] (name: "/pkgs/${name}"))
    // {
      fetchFromGitHub = _: "/basalt-source";
      writeText = _: text: text;
    };
  module = feature.nixos.module {inherit pkgs;};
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
  bifrostModule = bifrostFeature.nixos.module {
    config = {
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
          max-context = 131072;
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
      proxy = services."basalt@".requires;
    };
    expected = {
      container = ["basalt-prepare.service"];
      proxy = ["docker-basalt.service"];
    };
  };
  testProxyWaitsForLoadedModel = {
    expr = lib.hasInfix ".loaded == true and .loading == false" (lib.last services."basalt@".serviceConfig.ExecStartPre);
    expected = true;
  };
  testModelDownloadIsPinnedAndVerified = {
    expr = lib.all (text: lib.hasInfix text services.basalt-prepare.script) [
      "/resolve/${model.basalt.revision}/${model.basalt.file}"
      model.basalt.sha256
      "sha256sum --check"
      "--continue-at -"
      "/bin/mv"
      "BASALT_MODELS=qwen4exp"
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
      args = ["--kv" "int8" "--max-running" "16" "--vram-reserve-mib" "6144"];
      efforts = ["xhigh" "high" "low" "off"];
    };
  };
  testIdleShutdownRetained = {
    expr = lib.hasInfix "'basalt@*.service'" services.basalt-idle-stop.script && lib.hasInfix "stop docker-basalt.service" services.basalt-idle-stop.script;
    expected = true;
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
      models = ["qwen4:35b-a3b"];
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
  testEgressProxyResolvesGayming = {
    expr = lib.hasInfix "extra_hosts: [\"gayming:10.10.50.10\"]" (builtins.readFile ../docker/stacks/bifrost/compose.yml);
    expected = true;
  };
}
