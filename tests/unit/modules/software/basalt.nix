{
  lib,
  self,
  nativeHosts,
}: let
  catalog = import ../../../../lib/ai {inherit lib;};
  feature = builtins.head (import ../../../../modules/software/basalt.nix {inherit lib;}).repository.features;
  inherit (import ../../../helpers/bifrost.nix {inherit lib;}) pkgs;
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
    testBaseImagesArePinnedByDigest = {
      expr = map (stage:
        builtins.match ".*--build-context '?nvcr.io/nvidia/cuda:13.0.2-${stage}-ubuntu24.04=docker-image://nvcr.io/nvidia/cuda:13.0.2-${stage}-ubuntu24.04@sha256:[0-9a-f]{64}'? .*" (lib.replaceStrings ["\n"] [" "] services.basalt-prepare.script)
        != null) ["devel" "runtime"];
      expected = [true true];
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
  }
  // lib.optionalAttrs (nativeHosts self.nixosConfigurations != {}) (let
    inherit (self.nixosConfigurations.gayming) config;
    topology = import ../../../../lib/ai/topology.nix;
  in {
    testBasaltIsLimitedToHomeAndLocalContainers = {
      expr = builtins.filter (lib.hasInfix "dport ${toString topology.basalt.port} ") (lib.splitString "\n" config.networking.firewall.extraInputRules);
      expected = [
        "ip saddr ${topology.homeNetwork} tcp dport ${toString topology.basalt.port} accept"
        ''iifname "br-*" tcp dport ${toString topology.basalt.port} accept''
      ];
    };
  })
