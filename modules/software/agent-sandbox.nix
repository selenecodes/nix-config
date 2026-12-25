# Runs AI coding agents in a small virtual machine, managed by OpenShell. Off by default.
#
# The `agent-vm` command copies the current Git project into the VM and returns the agent's work as
# a patch. The VM has no network card: every request goes through a proxy on the host that only
# allows Bifrost. The normal `claude`, `codex` and `opencode` commands do not change.
# How to use it: docs/agent-sandbox.md
# See: https://github.com/ai-openshell/openshell
{inputs, ...}: let
  topology = import ../../lib/ai/topology.nix;
in {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module = {
          config,
          lib,
          pkgs,
          ...
        }: let
          cfg = config.myConfig.agentSandbox;
          hmPrograms = config.home-manager.users.${config.myConfig.user.name}.programs;
          openshell = import ../../lib/openshell {
            inherit pkgs;
            kernelSource = inputs.openshell-kernels;
          };
          yaml = pkgs.formats.yaml {};
          toml = pkgs.formats.toml {};

          # OpenShell's name for the host's loopback address. The proxy connects from the host, so
          # Bifrost stays on 127.0.0.1.
          # See: https://github.com/ai-openshell/openshell/blob/v0.1.14/docs/how-it-works/policies/schema.mdx
          bifrostHost = "host.openshell.internal";
          bifrostPort = 4000;
          forGuest = settings:
            builtins.fromJSON (builtins.replaceStrings
              [topology.bifrost.url]
              ["http://${bifrostHost}:${toString bifrostPort}"]
              (builtins.toJSON settings));

          codexSettings = forGuest (hmPrograms.codex.settings
            // hmPrograms.codex.profiles.bifrost
            // {
              # The VM is the sandbox. The guest kernel lacks what Codex' own sandbox needs.
              # See: https://developers.openai.com/codex/config-reference
              sandbox_mode = "danger-full-access";
            });
          opencodeModel = hmPrograms.opencode.settings.model;
          opencodeSettings = forGuest (lib.recursiveUpdate
            # The plugin comes from npm and Bifrost's MCP tools hold credentials, so leave both out.
            (removeAttrs hmPrograms.opencode.settings ["plugins" "mcp"])
            {
              # Without the plugin, the default model has to be listed here.
              providers.bifrost.models.${lib.removePrefix "bifrost/" opencodeModel} = {
                name = opencodeModel;
                limit.context = topology.bifrost.azureContextLimit;
              };
            });
          home = pkgs.linkFarm "openshell-agent-home" {
            ".claude/settings.json" = (pkgs.formats.json {}).generate "claude-settings.json" (forGuest hmPrograms.claude-code.settings);
            ".codex/config.toml" = toml.generate "codex-config.toml" codexSettings;
            ".config/opencode/opencode.json" = (pkgs.formats.json {}).generate "opencode.json" opencodeSettings;
            ".gitconfig" = pkgs.writeText "gitconfig" (lib.generators.toGitINI {
              user = {
                name = "Sandboxed agent";
                email = "agent@localhost";
              };
            });
          };
          agents = {
            claude = hmPrograms.claude-code.package;
            codex = hmPrograms.codex.package;
            opencode = hmPrograms.opencode.package;
          };
          image = openshell.image {
            inherit home;
            agents = lib.attrValues agents;
          };

          bifrostEndpoint = path: {
            host = bifrostHost;
            port = bifrostPort;
            inherit path;
            protocol = "rest";
            # Block requests that match no rule. The default, "audit", only logs them.
            enforcement = "enforce";
            rules = map (method: {allow = {inherit method path;};}) ["GET" "POST"];
          };
          # Only the model API. Bifrost's /mcp stays closed: its tools use GitLab and Sigrid tokens.
          agentPolicy = package: path: {
            endpoints = [(bifrostEndpoint path)];
            binaries = [{path = "${package}/**";}];
          };
          claudePath = "/anthropic/v1/**";
          policy = {
            version = 1;
            filesystem_policy = {
              # The agent can write to its home directory in the VM, which holds the project copy.
              include_workdir = true;
              # Everything it needs to run programs, but not to change them.
              read_only = ["/bin" "/dev/urandom" "/etc" "/lib64" "/nix" "/proc" "/usr"];
              read_write = ["/dev/null" "/tmp"];
            };
            # Refuse to start when Landlock can't apply the rules above.
            # See: https://docs.kernel.org/userspace-api/landlock.html
            landlock.compatibility = "hard_requirement";
            network_policies = {
              claude = agentPolicy agents.claude claudePath;
              codex = agentPolicy agents.codex "/v1/**";
              opencode = agentPolicy agents.opencode "/v1/**";
            };
          };
          # The agent gets a placeholder. The proxy on the host puts the token in the request, and
          # only for this address.
          # See: https://github.com/ai-openshell/openshell/blob/v0.1.14/docs/how-it-works/providers/profiles.mdx
          claudeProfile = {
            id = "claude-subscription";
            display_name = "Claude subscription";
            description = "Claude Code token that Bifrost forwards to Anthropic";
            category = "agent";
            credentials = [
              {
                name = "oauth_token";
                description = "Token from `claude setup-token`";
                env_vars = ["CLAUDE_CODE_OAUTH_TOKEN"];
                required = true;
                auth_style = "bearer";
                header_name = "authorization";
              }
            ];
            endpoints = [(bifrostEndpoint claudePath)];
            # No version, so the stored login survives updates.
            binaries = ["/nix/store/*-claude-code-*/**"];
          };

          gatewayPort = 17670;
          gateway = {
            openshell = {
              version = 2;
              gateway = {
                # Listen on this machine only.
                bind_address = "127.0.0.1:${toString gatewayPort}";
                # Never fall back to containers.
                compute_driver = "vm";
              };
              drivers.vm = rec {
                # The guest's kernel, and the program that runs as its first process.
                kernel_path = "${openshell.kernel}/bzImage";
                sandbox_runtime_path = lib.getExe openshell.guest;
                # Only starts the VM that unpacks the agent image. Pinned by digest, and downloaded
                # at the first start because the driver only accepts a registry address here.
                # See: https://hub.docker.com/_/debian
                bootstrap_image = "docker.io/library/debian:13-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979";
                # For a plain `openshell sandbox create`. Upstream's default has no digest.
                default_image = bootstrap_image;
                # Needed to start a VM from the image that Nix built.
                allow_driver_config = true;
                # Host folders never appear in the VM.
                enable_bind_mounts = false;
                # Resources of each VM.
                vcpus = cfg.cores;
                mem_mib = cfg.memory;
                # The disk file is sparse: it only takes the space the VM really uses.
                overlay_disk_mib = cfg.diskSize;
              };
            };
          };

          generated = default:
            lib.mkOption {
              type = lib.types.raw;
              readOnly = true;
              internal = true;
              inherit default;
            };

          agentVm = pkgs.writeShellApplication {
            name = "agent-vm";
            runtimeInputs = [openshell.cli pkgs.coreutils pkgs.git pkgs.gnugrep pkgs.systemd];
            runtimeEnv = {
              OPENSHELL_TELEMETRY_ENABLED = "false";
              OPENSHELL_GATEWAY = "openshell";
              AGENT_VM_ENDPOINT = "https://127.0.0.1:${toString gatewayPort}";
              AGENT_VM_IMAGE = image;
              AGENT_VM_POLICY = yaml.generate "openshell-policy.yaml" policy;
              AGENT_VM_CLAUDE_PROFILE = yaml.generate "claude-subscription.yaml" claudeProfile;
            };
            text = builtins.readFile ../../scripts/agent-vm.sh;
          };
        in {
          options.myConfig.agentSandbox = {
            enable = lib.mkEnableOption "the agent-vm command, which runs AI agents in an OpenShell VM";
            cores = lib.mkOption {
              type = lib.types.ints.between 1 255;
              default = 4;
              description = "CPU cores of each agent VM.";
            };
            memory = lib.mkOption {
              type = lib.types.ints.positive;
              default = 8192;
              description = "Memory of each agent VM in MiB.";
            };
            diskSize = lib.mkOption {
              type = lib.types.ints.positive;
              default = 16384;
              description = "Largest size of each agent VM's disk in MiB.";
            };
            # The generated settings, for the tests.
            policy = generated policy;
            claudeProfile = generated claudeProfile;
            gateway = generated gateway;
          };

          config = lib.mkIf cfg.enable {
            assertions = [
              {
                assertion = pkgs.stdenv.hostPlatform.isx86_64;
                message = "myConfig.agentSandbox only has a guest kernel and binaries for x86_64-linux.";
              }
              {
                assertion = lib.elem "kvm-amd" config.boot.kernelModules || lib.elem "kvm-intel" config.boot.kernelModules;
                message = "myConfig.agentSandbox needs KVM: load kvm-amd or kvm-intel with boot.kernelModules.";
              }
            ];

            environment.systemPackages = [openshell.cli agentVm];
            # Also for the plain `openshell` command.
            # See: https://github.com/ai-openshell/openshell/blob/v0.1.14/README.md
            environment.variables.OPENSHELL_TELEMETRY_ENABLED = "false";

            # Not started at login: `agent-vm` starts it.
            systemd.user.services.openshell-gateway = {
              description = "OpenShell gateway for agent VMs";
              documentation = ["https://github.com/ai-openshell/openshell"];
              # mke2fs, debugfs and e2fsck prepare the VM disks.
              path = [pkgs.e2fsprogs];
              environment = {
                OPENSHELL_TELEMETRY_ENABLED = "false";
                # Ignore extra settings files in the home directory.
                OPENSHELL_GATEWAY_CONFIG_DIR = "";
              };
              serviceConfig = {
                # The gateway and the VM driver in one program.
                ExecStart = "${lib.getExe openshell.gateway} --config ${toml.generate "openshell-gateway.toml" gateway}";
                # Try again after a crash.
                Restart = "on-failure";
                RestartSec = 5;

                # Holds certificates, the token database, images and VM disks.
                StateDirectory = "openshell";
                StateDirectoryMode = "0700";
                # Holds the client certificate for the `openshell` command.
                ConfigurationDirectory = "openshell";
                ConfigurationDirectoryMode = "0700";
                # Only the user can read new files.
                UMask = "0077";
                # Hide every home directory and /run/user. Only the two folders above come back.
                # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#ProtectHome=
                ProtectHome = "tmpfs";
                # Everything else on the disk is read-only.
                # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#ProtectSystem=
                ProtectSystem = "strict";
                # Its own empty /tmp, which holds the sockets to the VMs.
                PrivateTmp = true;
                # Hide decrypted secrets, and sockets that would give control over the host.
                # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#ReadWritePaths=
                InaccessiblePaths = ["-/run/secrets" "-/run/secrets.d" "-/run/docker.sock" "-/run/podman" "-/run/dbus"];

                # No new rights through setuid programs, and no capabilities at all.
                # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#Security
                NoNewPrivileges = true;
                CapabilityBoundingSet = "";
                RestrictSUIDSGID = true;
                # The gateway makes no containers, so it needs no namespaces.
                RestrictNamespaces = true;
                # Block rarely used CPU modes and realtime scheduling.
                LockPersonality = true;
                RestrictRealtime = true;
                # Only the system calls of normal services, and no 32-bit ones.
                # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#SystemCallFilter=
                SystemCallArchitectures = "native";
                SystemCallFilter = ["@system-service"];
                SystemCallErrorNumber = "EPERM";
                # No access to kernel settings, modules, logs, cgroups, the clock or the host name.
                # PrivateDevices stays off, because it would hide /dev/kvm.
                # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#ProtectKernelTunables=
                ProtectKernelTunables = true;
                ProtectKernelModules = true;
                ProtectKernelLogs = true;
                ProtectControlGroups = true;
                ProtectClock = true;
                ProtectHostname = true;
                # Unix sockets to the VMs, the internet, and netlink to read local network details.
                RestrictAddressFamilies = ["AF_UNIX" "AF_INET" "AF_INET6" "AF_NETLINK"];
              };
            };
          };
        };
      };
    }
  ];
}
