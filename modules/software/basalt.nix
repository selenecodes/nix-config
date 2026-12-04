{lib, ...}: let
  catalog = import ../../lib/ai {inherit lib;};
  model = catalog.basalt.activeModel;
  topology = import ../../lib/ai/topology.nix;
  port = topology.basalt.port;
  backendPort = 8001;
  idleTimeout = "15min";
  idleTimeoutSeconds = 15 * 60;
in {
  repository.features = [
    {
      nixos = {
        targets = ["gayming"];
        module = {pkgs, ...}: let
          revision = "f16feaf794f3d8caa1887e9bfc076a8f355d7778";
          source = pkgs.fetchFromGitHub {
            owner = "jesdga95";
            repo = "basalt";
            rev = revision;
            hash = "sha256-mM7Ix0l2P9jhgUXA8rjd6253xYF9WLCa/d7BvjsHLGc=";
          };
          image = "local/basalt:${revision}-cuda13.0.2-qwen4exp";
          modelDirectory = "/var/lib/basalt/models/${model.basalt.revision}";
          modelPath = "${modelDirectory}/${model.basalt.file}";
          modelUrl = "https://huggingface.co/${model.providerModel}/resolve/${model.basalt.revision}/${model.basalt.file}";
          servingConfig = pkgs.writeText "basalt_config.json" (builtins.toJSON {
            version = 2;
            models = [
              {
                model = "/models/${model.basalt.file}";
                alias = model.name;
                max-context = model.limits.context;
              }
            ];
            server = {
              inherit port;
              allowed-host = [topology.basalt.host];
            };
          });
        in {
          networking.firewall.allowedTCPPorts = [port];
          virtualisation.oci-containers.backend = "docker";
          virtualisation.oci-containers.containers.basalt = {
            inherit image;
            autoStart = false;

            # The socket-activated proxy owns the public port.
            ports = ["127.0.0.1:${toString backendPort}:${toString port}"];

            volumes = [
              "/var/lib/basalt:/data"
              "${modelDirectory}:/models:ro"
              "${servingConfig}:/data/basalt_config.json:ro"
            ];

            extraOptions = [
              "--device=nvidia.com/gpu=all"
              "--ipc=host"
              "--ulimit=memlock=-1:-1"
            ];

            cmd = model.basalt.args;
          };

          systemd = {
            sockets.basalt = {
              wantedBy = ["sockets.target"];
              socketConfig = {
                ListenStream = port;
                Accept = true;
              };
            };

            services = {
              basalt-prepare = {
                description = "Build Basalt and download the verified Qwen4 pack";
                wantedBy = ["multi-user.target"];
                requires = ["docker.service"];
                wants = ["network-online.target"];
                after = ["docker.service" "network-online.target"];
                serviceConfig = {
                  Type = "oneshot";
                  RemainAfterExit = true;
                  StateDirectory = "basalt";
                  StateDirectoryMode = "0700";
                  TimeoutStartSec = "infinity";
                };
                script = ''
                  if ! ${pkgs.docker}/bin/docker image inspect ${lib.escapeShellArg image} > /dev/null 2>&1; then
                    ${pkgs.docker}/bin/docker build --build-arg CUDA_TAG=13.0.2 --build-arg BASALT_MODELS=qwen4exp \
                      --tag ${lib.escapeShellArg image} ${source}
                  fi
                  ${pkgs.coreutils}/bin/mkdir -p ${lib.escapeShellArg modelDirectory}
                  if [ ! -e ${lib.escapeShellArg modelPath} ]; then
                    ${pkgs.curl}/bin/curl --fail --location --retry 5 --continue-at - \
                      --output ${lib.escapeShellArg "${modelPath}.part"} ${lib.escapeShellArg modelUrl}
                    if ! echo ${lib.escapeShellArg "${model.basalt.sha256}  ${modelPath}.part"} | ${pkgs.coreutils}/bin/sha256sum --check; then
                      ${pkgs.coreutils}/bin/rm -f ${lib.escapeShellArg "${modelPath}.part"}
                      exit 1
                    fi
                    ${pkgs.coreutils}/bin/mv ${lib.escapeShellArg "${modelPath}.part"} ${lib.escapeShellArg modelPath}
                  fi
                '';
              };
              docker-basalt = {
                requires = ["basalt-prepare.service"];
                after = ["basalt-prepare.service"];
              };
              "basalt@" = {
                requires = ["docker-basalt.service"];
                after = ["docker-basalt.service"];
                serviceConfig = {
                  StandardInput = "socket";
                  StandardOutput = "socket";

                  # Use < /dev/null so curl/bash don't accidentally consume the incoming HTTP request bytes
                  ExecStartPre = [
                    "${pkgs.bash}/bin/bash -c '${pkgs.coreutils}/bin/touch /run/basalt-last-request < /dev/null'"
                    "${pkgs.bash}/bin/bash -c 'until ${pkgs.curl}/bin/curl --fail --silent --max-time 5 http://127.0.0.1:${toString backendPort}/health | ${pkgs.jq}/bin/jq --exit-status \".loaded == true and .loading == false\" > /dev/null; do sleep 1; done < /dev/null'"
                  ];
                  ExecStart = "${pkgs.socat}/bin/socat STDIO TCP4:127.0.0.1:${toString backendPort}";
                  TimeoutStartSec = "10min";
                };
              };

              basalt-idle-stop = {
                serviceConfig.Type = "oneshot";
                script = ''
                  if ${pkgs.systemd}/bin/systemctl is-active --quiet 'basalt@*.service'; then
                    exit 0
                  fi

                  if [ -e /run/basalt-last-request ]; then
                    now="$(${pkgs.coreutils}/bin/date +%s)"
                    lastRequest="$(${pkgs.coreutils}/bin/date -r /run/basalt-last-request +%s)"
                    if [ "$((now - lastRequest))" -ge ${toString idleTimeoutSeconds} ]; then
                      ${pkgs.systemd}/bin/systemctl stop docker-basalt.service
                    fi
                  fi
                '';
              };
            };

            timers.basalt-idle-stop = {
              wantedBy = ["timers.target"];
              timerConfig = {
                OnBootSec = idleTimeout;
                OnUnitActiveSec = "1min";
              };
            };
          };
        };
      };
    }
  ];
}
