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
    # This test tests the hosts that receive the Basalt feature to ensure the model server is not set
    # up on the laptop.
    testBasaltTargetsOnlyGayming = {
      expr = feature.nixos.targets;
      expected = ["gayming"];
    };
    # This test tests the generated Basalt configuration file to ensure the server uses the model,
    # name, context, port and host name that clients expect.
    testBasaltServingConfigMatchesCatalog = {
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
    # This test tests the ports of the socket and the container to ensure requests go through the
    # socket, which starts the container only when it is needed.
    testSocketOwnsPublicPortAndContainerStaysLocal = {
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
    # This test tests the required services of the container and the proxy to ensure the container
    # needs a prepared model and the proxy needs a container.
    testBasaltContainerAndProxyRequireTheirPredecessors = {
      expr = {
        container = services.docker-basalt.requires;
        proxy = services.basalt.requires;
      };
      expected = {
        container = ["basalt-prepare.service"];
        proxy = ["docker-basalt.service"];
      };
    };
    # This test tests the text of the check that runs after the preparation to ensure it uses the same
    # mounts, image, user and model file as the real container.
    testPreparationScriptChecksContainerMountsAndModel = {
      expr =
        lib.all (arg: lib.hasInfix arg services.basalt-prepare.serviceConfig.ExecStartPost)
        (container.volumes ++ [container.image "--user=0:0" "/models/${model.basalt.file}"]);
      expected = true;
    };
    # This test tests the text of the command that runs before the proxy starts to ensure traffic is
    # only accepted when Basalt reports that the model is loaded.
    testProxyStartScriptWaitsForLoadedModel = {
      expr = lib.hasInfix ".loaded == true and .loading == false" services.basalt.serviceConfig.ExecStartPre;
      expected = true;
    };
    # This test tests the text of the script that prepares Basalt to ensure it asks for a fixed model
    # version, checks its hash, resumes downloads and gives up on a stalled connection.
    testPreparationScriptPinsAndVerifiesDownloads = {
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
    # This test tests the CUDA images in the build command to ensure a changed tag cannot silently
    # change what the image is built from.
    testCudaBaseImagesArePinnedByDigest = {
      expr = map (stage:
        builtins.match ".*--build-context '?nvcr.io/nvidia/cuda:13.0.2-${stage}-ubuntu24.04=docker-image://nvcr.io/nvidia/cuda:13.0.2-${stage}-ubuntu24.04@sha256:[0-9a-f]{64}'? .*" (lib.replaceStrings ["\n"] [" "] services.basalt-prepare.script)
        != null) ["devel" "runtime"];
      expected = [true true];
    };
    # This test tests the arguments of the container and the reasoning efforts of the model to ensure
    # the cache format, the number of requests and the reserved video memory stay as chosen.
    testBasaltUsesChosenMemorySettingsAndReasoningEfforts = {
      expr = {
        args = container.cmd;
        efforts = model.reasoningEfforts;
      };
      expected = {
        args = ["--kv" "int8" "--max-running" "16" "--vram-reserve-mib" "4608"];
        efforts = ["xhigh" "high" "medium" "low"];
      };
    };
    # This test tests the start and stop commands of the proxy to ensure an unused model frees the
    # graphics card.
    testIdleProxyStopsContainerAfterFifteenMinutes = {
      expr = {
        inherit (services.basalt.serviceConfig) ExecStart ExecStopPost;
      };
      expected = {
        ExecStart = "/pkgs/systemd/lib/systemd/systemd-socket-proxyd --exit-idle-time=15min 127.0.0.1:8001";
        ExecStopPost = "/pkgs/systemd/bin/systemctl stop --no-block docker-basalt.service";
      };
    };
    # This test tests the basalt-start and basalt-stop commands to ensure a manual start still stops
    # when idle, and a manual stop is not undone by the next request.
    testManualCommandsControlSocketProxyAndContainer = {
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
    # This test tests the sudo rules for Basalt to ensure the user can start and stop it without a
    # password, but gets no other rights from these rules.
    testSudoAllowsOnlyExactBasaltCommandsWithoutPassword = {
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
    # This test tests the user service that runs when the desktop starts to ensure the graphics card
    # is free at the start of every desktop session.
    testDesktopLoginStopsBasalt = {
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
    # This test tests the units that the proxy is part of to ensure stopping the socket also ends
    # connections that were already accepted.
    testBasaltProxyStopsTogetherWithItsSocket = {
      expr = services.basalt.partOf;
      expected = ["basalt.socket"];
    };
  }
  // lib.optionalAttrs (nativeHosts self.nixosConfigurations != {}) (let
    inherit (self.nixosConfigurations.gayming) config;
    topology = import ../../../../lib/ai/topology.nix;
  in {
    # This test tests the firewall rules of gayming for the Basalt port to ensure other networks
    # cannot use the model server.
    testBasaltPortIsOpenOnlyToHomeAndLocalContainers = {
      expr = builtins.filter (lib.hasInfix "dport ${toString topology.basalt.port} ") (lib.splitString "\n" config.networking.firewall.extraInputRules);
      expected = [
        "ip saddr ${topology.homeNetwork} tcp dport ${toString topology.basalt.port} accept"
        ''iifname "br-*" tcp dport ${toString topology.basalt.port} accept''
      ];
    };
  })
