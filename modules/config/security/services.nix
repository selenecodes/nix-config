# Service sandboxing: limit what a system service can reach if it is taken over.
#
# Add a service to `myConfig.security.services.sandboxed` to give it the profile below. Every
# setting is a default, so a plain value in `systemd.services.<name>.serviceConfig` replaces it.
#
# Not a boundary for services that use the Docker socket (docker-basalt, basalt-prepare). Whoever
# reaches that socket can start a container with full access to this host, so they are still root.
{lib, ...}: let
  profile = {
    # ====================================
    # Privileges
    # ====================================
    # Setuid programs such as sudo give no extra rights.
    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#NoNewPrivileges=
    NoNewPrivileges = true;
    # Remove every root privilege, also from services that run as root.
    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#CapabilityBoundingSet=
    CapabilityBoundingSet = "";
    # Give no root privileges to services that run as another user.
    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#AmbientCapabilities=
    AmbientCapabilities = "";
    # Do not create setuid or setgid files, which others could use to gain rights.
    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#RestrictSUIDSGID=
    RestrictSUIDSGID = true;
    # Do not create namespaces, which expose a lot of extra kernel code.
    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#RestrictNamespaces=
    RestrictNamespaces = true;

    # ====================================
    # Files and devices
    # ====================================
    # Make all files read-only, except folders such as StateDirectory.
    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#ProtectSystem=
    ProtectSystem = "strict";
    # Hide /home, /root and /run/user.
    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#ProtectHome=
    ProtectHome = true;
    # Use a private /tmp and /var/tmp.
    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#PrivateTmp=
    PrivateTmp = true;
    # Show only harmless devices such as /dev/null, no disks or GPUs.
    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#PrivateDevices=
    PrivateDevices = true;
    # Only the service's own user can read the files it creates.
    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#UMask=
    UMask = "0077";

    # ====================================
    # Kernel and system settings
    # ====================================
    # Do not change kernel settings in /proc and /sys.
    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#ProtectKernelTunables=
    ProtectKernelTunables = true;
    # Do not load kernel modules.
    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#ProtectKernelModules=
    ProtectKernelModules = true;
    # Do not read or write the kernel log.
    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#ProtectKernelLogs=
    ProtectKernelLogs = true;
    # Do not change the control groups that systemd uses to limit services.
    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#ProtectControlGroups=
    ProtectControlGroups = true;
    # Do not change the clock.
    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#ProtectClock=
    ProtectClock = true;
    # Do not change the host name.
    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#ProtectHostname=
    ProtectHostname = true;

    # ====================================
    # System calls
    # ====================================
    # Do not ask for realtime scheduling, which can freeze the system.
    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#RestrictRealtime=
    RestrictRealtime = true;
    # Do not switch to the behaviour of another Unix system, which is rarely tested.
    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#LockPersonality=
    LockPersonality = true;
    # Block 32-bit system calls, which get less testing.
    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#SystemCallArchitectures=
    SystemCallArchitectures = "native";
    # Allow the calls that normal services use, minus those for administrators.
    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#SystemCallFilter=
    SystemCallFilter = ["@system-service" "~@privileged @resources"];
    # Return an error for a blocked call instead of killing the service.
    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#SystemCallErrorNumber=
    SystemCallErrorNumber = "EPERM";

    # ====================================
    # Network
    # ====================================
    # Only local sockets. Services that use the network name the types they need.
    # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#RestrictAddressFamilies=
    RestrictAddressFamilies = ["AF_UNIX"];
  };

  # The profile hides /root, where the Docker client keeps its settings and build state.
  dockerClient.environment.DOCKER_CONFIG = "/tmp/docker";

  # Basalt's own Docker network, and the name of its interface on this host.
  network = "basalt";
  bridge = "basalt0";
in {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module = {config, ...}: {
          options.myConfig.security.services.sandboxed = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [];
            example = ["wake-on-lan"];
            description = "System services that get the sandbox profile.";
          };

          config.systemd.services = lib.genAttrs config.myConfig.security.services.sandboxed (_: {
            serviceConfig = lib.mapAttrs (_: lib.mkDefault) profile;
          });
        };
      };
    }
    {
      nixos = {
        targets = ["gayming"];
        module = {pkgs, ...}: {
          myConfig.security.services.sandboxed = ["wake-on-lan" "basalt" "basalt-prepare" "docker-basalt"];

          systemd.services = {
            wake-on-lan = {
              # Show only the programs it runs, not the rest of the file system.
              # See: https://github.com/NixOS/nixpkgs/blob/master/nixos/modules/security/systemd-confinement.nix
              confinement = {
                enable = true;
                packages = [pkgs.ethtool];
              };
              serviceConfig = {
                # Run as a temporary user instead of root.
                # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#DynamicUser=
                DynamicUser = true;
                # Changing network card settings needs this one privilege.
                # See: https://man7.org/linux/man-pages/man7/capabilities.7.html
                CapabilityBoundingSet = "CAP_NET_ADMIN";
                AmbientCapabilities = "CAP_NET_ADMIN";
                # That privilege does not count for the host's network cards in a user namespace,
                # which confinement turns on.
                # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#PrivateUsers=
                PrivateUsers = false;
                # ethtool talks to the kernel through these sockets.
                # See: https://docs.kernel.org/networking/ethtool-netlink.html
                RestrictAddressFamilies = ["AF_INET" "AF_NETLINK"];
                # It sends nothing over the network.
                # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.resource-control.html
                IPAddressDeny = "any";
              };
            };

            # The proxy that other computers connect to.
            basalt.serviceConfig = {
              # Run as a temporary user instead of root, so it cannot use the Docker socket.
              # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#DynamicUser=
              DynamicUser = true;
              RestrictAddressFamilies = ["AF_INET" "AF_INET6" "AF_UNIX"];
              # It can only connect to this host. Incoming connections use the socket that systemd
              # opened, which this does not limit.
              # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.resource-control.html
              IPAddressDeny = "any";
              IPAddressAllow = "localhost";
            };

            # Downloads the model, so it needs the internet.
            basalt-prepare =
              dockerClient
              // {
                serviceConfig.RestrictAddressFamilies = ["AF_INET" "AF_INET6" "AF_UNIX"];
              };

            docker-basalt =
              dockerClient
              // {
                # Recreate the network each time, because the weekly Docker cleanup removes it.
                preStart = ''
                  docker network inspect ${network} > /dev/null 2>&1 ||
                    docker network create --opt com.docker.network.bridge.name=${bridge} ${network}
                '';
                # The Docker client only uses a local socket. Docker itself downloads and connects.
                # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#PrivateNetwork=
                serviceConfig.PrivateNetwork = true;
              };
          };

          # ====================================
          # Basalt container
          # ====================================
          # Upstream recommends the first four settings.
          # See: https://github.com/jesdga95/basalt/blob/c76e53e79a4825f6ff9373613e1b87b1bb42e6e5/docs/platforms.md#container-image
          virtualisation.oci-containers.containers.basalt = {
            # Remove every root privilege inside the container.
            # See: https://docs.docker.com/engine/containers/run/#runtime-privilege-and-linux-capabilities
            capabilities.ALL = false;
            # Basalt only needs to write to /data and /tmp.
            # See: https://docs.docker.com/engine/storage/tmpfs/
            tmpFs."/tmp" = [];
            extraOptions = [
              # Make the rest of the container read-only.
              # See: https://docs.docker.com/reference/cli/docker/container/run/#read-only
              "--read-only"
              # Setuid programs give no extra rights.
              # See: https://docs.docker.com/reference/cli/docker/container/run/#security-opt
              "--security-opt=no-new-privileges"
              # Docker forwards name lookups through this host, past the rule below. Send them to the
              # container itself, where nothing answers.
              # See: https://docs.docker.com/engine/network/#dns-services
              "--dns=127.0.0.1"
            ];
            # A network of its own, so the rule below only applies to Basalt.
            # See: https://docs.docker.com/engine/network/drivers/bridge/
            networks = [network];
          };

          # Block everything Basalt tries to send to other devices. The model is already here, and
          # prompts should not leave this host. Requests arrive through the proxy above, which is
          # local traffic and never passes this rule.
          # See: https://wiki.nftables.org/wiki-nftables/index.php/Netfilter_hooks
          networking.nftables.tables.basalt-offline = {
            family = "inet";
            content = ''
              chain forward {
                type filter hook forward priority filter; policy accept;
                iifname "${bridge}" drop
              }
            '';
          };
        };
      };
    }
  ];
}
