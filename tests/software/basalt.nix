{
  lib,
  forHosts,
}: let
  catalog = import ../../lib/ai {inherit lib;};
  feature = builtins.head (import ../../modules/software/basalt.nix {inherit lib;}).repository.features;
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
in
  {
    # This test tests Basalt host targeting to ensure inference stays on the GPU server.
    testOnlyGaymingHostsBasalt = {
      expr = feature.nixos.targets;
      expected = ["gayming"];
    };
    # This test tests generated serving configuration to ensure served aliases and limits match the
    # client catalog.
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
    # This test tests public socket ownership to ensure idle requests reach the activation proxy.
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
    # This test tests inference dependencies to ensure containers cannot start before provisioning.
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
    # This test tests runtime mount validation to ensure missing model files stop startup early.
    testPreparationChecksRuntimeMounts = {
      expr =
        lib.all (arg: lib.hasInfix arg services.basalt-prepare.serviceConfig.ExecStartPost)
        (container.volumes ++ [container.image "--user=0:0" "/models/${model.basalt.file}"]);
      expected = true;
    };
    # This test tests proxy readiness to ensure cold starts cannot send traffic to an unloaded
    # model.
    testProxyWaitsForLoadedModel = {
      expr = lib.hasInfix ".loaded == true and .loading == false" services.basalt.serviceConfig.ExecStartPre;
      expected = true;
    };
    # This test tests model revision and digest checks to ensure upstream changes cannot silently
    # replace the weights.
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
    # This test tests container image pins to ensure mutable tags cannot change the deployed
    # runtime.
    testBaseImagesArePinnedByDigest = {
      expr = map (stage:
        builtins.match ".*--build-context '?nvcr.io/nvidia/cuda:13.0.2-${stage}-ubuntu24.04=docker-image://nvcr.io/nvidia/cuda:13.0.2-${stage}-ubuntu24.04@sha256:[0-9a-f]{64}'? .*" (lib.replaceStrings ["\n"] [" "] services.basalt-prepare.script)
        != null) ["devel" "runtime"];
      expected = [true true];
    };
    # This test tests KV cache sizing and the VRAM reserve to ensure inference leaves space for
    # desktop applications.
    testBasaltUsesInt8CacheAndDesktopReserve = {
      expr = {
        args = container.cmd;
        efforts = model.reasoningEfforts;
      };
      expected = {
        args = ["--kv" "int8" "--max-running" "16" "--vram-reserve-mib" "4608"];
        efforts = ["xhigh" "high" "medium" "low"];
      };
    };
    # This test tests idle shutdown to ensure inactive inference releases GPU memory.
    testIdleShutdownRetained = {
      expr = {
        inherit (services.basalt.serviceConfig) ExecStart ExecStopPost;
      };
      expected = {
        ExecStart = "/pkgs/systemd/lib/systemd/systemd-socket-proxyd --exit-idle-time=15min 127.0.0.1:8001";
        ExecStopPost = "/pkgs/systemd/bin/systemctl stop --no-block docker-basalt.service";
      };
    };
    # This test tests manual listener controls to ensure a manual stop cannot immediately reactivate
    # inference.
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
    # This test tests sudo command scope to ensure desktop users cannot run arbitrary privileged
    # commands.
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
    # This test tests desktop login cleanup to ensure the GPU is available for interactive work.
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
    # This test tests socket shutdown propagation to ensure existing clients cannot keep inference
    # alive.
    testStoppingSocketTerminatesAcceptedConnections = {
      expr = services.basalt.partOf;
      expected = ["basalt.socket"];
    };
  }
  // (forHosts ["gayming"] ({config, ...}: let
    topology = import ../../lib/ai/topology.nix;
  in {
    # This test tests inference firewall rules to ensure untrusted networks cannot submit inference
    # requests.
    testBasaltIsLimitedToHomeAndLocalContainers = {
      expr = builtins.filter (lib.hasInfix "dport ${toString topology.basalt.port} ") (lib.splitString "\n" config.networking.firewall.extraInputRules);
      expected = [
        "ip saddr ${topology.homeNetwork} tcp dport ${toString topology.basalt.port} accept"
        ''iifname "br-*" tcp dport ${toString topology.basalt.port} accept''
      ];
    };
  }))
