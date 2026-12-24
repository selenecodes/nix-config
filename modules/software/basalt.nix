{lib, ...}: let
  catalog = import ../../lib/ai {inherit lib;};
  model = catalog.basalt.activeModel;
  topology = import ../../lib/ai/topology.nix;
  port = topology.basalt.port;
  backendPort = 8001;
  idleTimeout = "15min";
in {
  repository.features = [
    {
      nixos = {
        targets = ["gayming"];
        module = {
          config,
          pkgs,
          ...
        }: let
          startCommand = "${pkgs.systemd}/bin/systemctl start basalt.socket basalt.service";
          stopCommand = "${pkgs.systemd}/bin/systemctl stop basalt.socket docker-basalt.service";
          revision = "c76e53e79a4825f6ff9373613e1b87b1bb42e6e5";
          source = pkgs.fetchFromGitHub {
            owner = "jesdga95";
            repo = "basalt";
            rev = revision;
            hash = "sha256-x4cCE8T8C13PKCt4gOZmBbxKDfA55zF1TNbyYe9SDRQ=";
          };
          cudaVersion = "13.0.2";
          # Basalt's Dockerfile picks its base images by tag. Build from these exact images instead.
          # When changing cudaVersion, look up both digests with:
          #   docker buildx imagetools inspect nvcr.io/nvidia/cuda:<version>-devel-ubuntu24.04
          baseImages = {
            "nvcr.io/nvidia/cuda:${cudaVersion}-devel-ubuntu24.04" = "sha256:5dc1bca23d05bd37b011be68ec470c03b403a5da07ec3a86e41af9470e9d0cc6";
            "nvcr.io/nvidia/cuda:${cudaVersion}-runtime-ubuntu24.04" = "sha256:6a0e31b59e70890446f2c17356d6efc0d54260090a8c63d6ca7c2ad049db95d2";
          };
          pinnedImages = lib.mapAttrsToList (name: digest: "${name}=docker-image://${name}@${digest}") baseImages;
          # Part of the tag, so changing a digest rebuilds the image.
          pinId = builtins.substring 0 8 (builtins.hashString "sha256" (toString pinnedImages));
          image = "local/basalt:${revision}-cuda${cudaVersion}-${pinId}-${model.basalt.architecture}";
          modelDirectory = "/var/lib/basalt/models/${model.basalt.revision}";
          modelPath = "${modelDirectory}/${model.basalt.file}";
          modelUrl = "https://huggingface.co/${model.providerModel}/resolve/${model.basalt.revision}/${model.basalt.file}";
          containerUser = "--user=0:0";
          volumes = [
            "/var/lib/basalt:/data"
            "${modelDirectory}:/models:ro"
            "${servingConfig}:/data/basalt_config.json:ro"
          ];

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
          environment.systemPackages = [
            (pkgs.writeShellScriptBin "basalt-start" "exec /run/wrappers/bin/sudo -n ${startCommand}")
            (pkgs.writeShellScriptBin "basalt-stop" "exec /run/wrappers/bin/sudo -n ${stopCommand}")
          ];
          security.sudo.extraRules = [
            {
              users = [config.myConfig.user.name];
              commands = map (command: {
                inherit command;
                options = ["NOPASSWD"];
              }) [startCommand stopCommand];
            }
          ];
          # The laptop and studio use Basalt from home. Containers on this host, such as
          # Bifrost, also work away from home.
          networking.firewall.extraInputRules = ''
            ip saddr ${topology.homeNetwork} tcp dport ${toString port} accept
            iifname "br-*" tcp dport ${toString port} accept
          '';
          virtualisation.oci-containers.containers.basalt = {
            inherit image;
            autoStart = false;

            # The socket-activated proxy owns the public port.
            ports = ["127.0.0.1:${toString backendPort}:${toString port}"];

            inherit volumes;

            extraOptions = [
              containerUser
              "--device=nvidia.com/gpu=all"
              "--ipc=host"
              "--ulimit=memlock=-1:-1"
            ];

            cmd = model.basalt.args;
          };

          systemd = {
            user.services.basalt-desktop-stop = {
              description = "Stop Basalt when logging into the desktop";
              wantedBy = ["graphical-session.target"];
              before = ["graphical-session.target"];
              partOf = ["graphical-session.target"];
              unitConfig.ConditionUser = config.myConfig.user.name;
              serviceConfig = {
                Type = "oneshot";
                RemainAfterExit = true;
                ExecStart = "/run/wrappers/bin/sudo -n ${stopCommand}";
              };
            };

            sockets.basalt = {
              wantedBy = ["sockets.target"];
              socketConfig = {
                ListenStream = port;
                # Accept = false (the default): a single basalt.service gets the
                # listening socket and handles every connection.
              };
            };

            services = {
              basalt-prepare = {
                description = "Build Basalt and download the verified ${model.displayName} pack";
                wantedBy = ["multi-user.target"];
                requires = ["docker.service"];
                wants = ["network-online.target"];
                after = ["sysinit.target" "basic.target" "docker.service" "network-online.target"];
                # Start at boot without holding up multi-user.target (and so the login session).
                conflicts = ["shutdown.target"];
                before = ["shutdown.target"];
                unitConfig.DefaultDependencies = false;
                serviceConfig = {
                  Type = "oneshot";
                  RemainAfterExit = true;
                  StateDirectory = "basalt";
                  StateDirectoryMode = "0700";
                  TimeoutStartSec = "infinity";
                  # Exercise the real mounts and user without starting CUDA or loading the model.
                  ExecStartPost = pkgs.writeShellScript "basalt-check-mounts" ''
                    exec ${pkgs.docker}/bin/docker run --rm --pull=never --network=none --read-only \
                      ${containerUser} ${lib.escapeShellArgs (map (volume: "--volume=${volume}") volumes)} \
                      --entrypoint /bin/sh ${lib.escapeShellArg image} -ec '
                        for file in "$@"; do
                          if ! [ -f "$file" ] || ! [ -s "$file" ] || ! [ -r "$file" ]; then
                            echo "Basalt cannot read $file or it is empty" >&2
                            exit 1
                          fi
                        done
                      ' check /data/basalt_config.json ${lib.escapeShellArg "/models/${model.basalt.file}"}
                  '';
                };
                script = ''
                  if ! ${pkgs.docker}/bin/docker image inspect ${lib.escapeShellArg image} > /dev/null 2>&1; then
                    ${pkgs.docker}/bin/docker build --build-arg CUDA_TAG=${cudaVersion} --build-arg BASALT_MODELS=${model.basalt.architecture} \
                      ${lib.concatMapStringsSep " " (pin: "--build-context ${lib.escapeShellArg pin}") pinnedImages} \
                      --tag ${lib.escapeShellArg image} ${source}
                  fi
                  ${pkgs.coreutils}/bin/mkdir -p ${lib.escapeShellArg modelDirectory}
                  if [ ! -e ${lib.escapeShellArg modelPath} ]; then
                    ${pkgs.curl}/bin/curl --fail --location --retry 5 --continue-at - \
                      --connect-timeout 30 --speed-limit 1024 --speed-time 120 \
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

              # Single proxy instance; matches basalt.socket by name.
              basalt = {
                description = "Basalt socket proxy";
                requires = ["docker-basalt.service"];
                after = ["docker-basalt.service"];
                # If the container stops, the proxy stops too.
                bindsTo = ["docker-basalt.service"];
                # Stopping the listener must also stop the proxy.
                partOf = ["basalt.socket"];
                serviceConfig = {
                  # Wait until the model is loaded before accepting traffic.
                  # Connections arriving meanwhile are queued by the socket.
                  ExecStartPre = "${pkgs.bash}/bin/bash -c 'until ${pkgs.curl}/bin/curl --fail --silent --max-time 5 http://127.0.0.1:${toString backendPort}/health | ${pkgs.jq}/bin/jq --exit-status \".loaded == true and .loading == false\" > /dev/null; do sleep 1; done'";
                  ExecStart = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd --exit-idle-time=${idleTimeout} 127.0.0.1:${toString backendPort}";
                  # The proxy exits when idle; shut the container down with it. The + runs only this
                  # command as root, because the proxy's own user may not stop services.
                  ExecStopPost = "+${pkgs.systemd}/bin/systemctl stop --no-block docker-basalt.service";
                  TimeoutStartSec = "10min";
                };
              };
            };
          };
        };
      };
    }
  ];
}
