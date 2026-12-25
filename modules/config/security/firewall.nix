# Firewall policy for both NixOS hosts.
#
# The ports that are open, and to whom, are listed in docs/firewall.md. Each service opens
# its own port next to its other settings. tests/security-firewall.nix fails when a module
# opens anything that is not on that list.
#
# The normal firewall only covers connections to the host itself. Docker needs IPv4 forwarding,
# which also lets other devices use the host as a router, and Docker and rootful Podman forward
# published ports. So forwarded traffic gets a table of its own here. Rootless Podman uses ordinary sockets of the user, so the
# normal firewall already covers its published ports.
{
  inputs,
  lib,
  ...
}: let
  topology = import ../../../lib/ai/topology.nix;

  # Bridges of Docker's default network, Docker's other networks and rootful Podman.
  containerInterfaces = ''{ "docker0", "br-*", "podman*" }'';

  # Private networks, link-local addresses and the tailnet.
  # See: https://www.iana.org/assignments/iana-ipv4-special-registry/iana-ipv4-special-registry.xhtml
  # See: https://tailscale.com/docs/reference/reserved-ip-addresses
  privateIpv4 = "{ 10.0.0.0/8, 100.64.0.0/10, 169.254.0.0/16, 172.16.0.0/12, 192.168.0.0/16 }";
  # fc00::/7 includes the tailnet's fd7a:115c:a1e0::/48.
  # See: https://www.iana.org/assignments/iana-ipv6-special-registry/iana-ipv6-special-registry.xhtml
  privateIpv6 = "{ fc00::/7, fe80::/10 }";

  # Log a few refused connections, so a network scan cannot fill the journal.
  logRefused = prefix: ''limit rate 10/minute burst 20 packets log level info prefix "${prefix}: "'';
in {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module = {
          config,
          lib,
          ...
        }: let
          firewall = config.myConfig.security.firewall;
          cfg = firewall.containers;
          ports = lib.concatMapStringsSep ", " toString cfg.reachablePublishedPorts;
        in {
          options.myConfig.security.firewall.forwardingInterfaces = lib.mkOption {
            type = lib.types.listOf (lib.types.strMatching "[a-zA-Z0-9_.-]+[*]?");
            default = [];
            example = ["vm-*"];
            description = ''
              Interfaces whose devices can open connections to other networks through this host,
              such as the interface of a virtual machine. Containers do not need this.
            '';
          };
          options.myConfig.security.firewall.containers = {
            blockPublishedPorts = lib.mkOption {
              type = lib.types.bool;
              default = true;
              description = "Only this host can reach the ports that containers publish.";
            };
            reachablePublishedPorts = lib.mkOption {
              type = lib.types.listOf lib.types.port;
              default = [];
              example = [3000];
              description = "Published host ports that the home network and the tailnet can still reach.";
            };
            blockPrivateNetworks = lib.mkOption {
              type = lib.types.bool;
              default = true;
              description = ''
                Containers can reach the Internet, but not the home network, the tailnet or other
                private networks. Does not cover rootless Podman or containers with `--network=host`.
              '';
            };
            allowedPrivateDestinations = lib.mkOption {
              type = lib.types.listOf (lib.types.submodule {
                options = {
                  address = lib.mkOption {
                    type = lib.types.strMatching "[0-9a-fA-F.:]+(/[0-9]+)?";
                    description = "IPv4 or IPv6 address, or a range such as 192.0.2.0/24.";
                  };
                  port = lib.mkOption {
                    type = lib.types.port;
                    description = "TCP port.";
                  };
                };
              });
              default = [];
              description = "Private destinations that containers can still reach.";
            };
          };

          config = {
            assertions = [
              {
                assertion = config.networking.nftables.enable;
                message = "The forwarding rules in modules/config/security/firewall.nix need networking.nftables.enable.";
              }
            ];

            # The laptop's Bifrost uses Basalt on gayming.
            myConfig.security.firewall.containers.allowedPrivateDestinations = [
              {
                inherit (topology.gayming) address;
                inherit (topology.basalt) port;
              }
            ];

            networking = {
              firewall = {
                # ====================================
                # Incoming connections
                # ====================================
                # Drop packets whose source address this host has no route to at all.
                # Not "strict", which also wants the reply to leave through the same interface.
                # That breaks Tailscale's subnet routes and exit nodes, and using Wi-Fi and a
                # cable at the same time.
                # See: https://wiki.nixos.org/wiki/Tailscale
                checkReversePath = "loose";
                # Log refused TCP connections. Runs after all rules that accept something.
                # logRefusedConnections does the same without a limit.
                # Read them with: journalctl -k --grep 'refused'
                # See: https://wiki.nftables.org/wiki-nftables/index.php/Rate_limiting_matchings
                extraInputRules = lib.mkAfter ''
                  meta pkttype host tcp flags syn / fin,syn,rst,ack ${logRefused "refused connection"}
                '';
              };

              # ====================================
              # Forwarded connections
              # ====================================
              # Containers can reach the Internet and each other, but not private networks, and only
              # this host reaches their ports. Other devices cannot use this host as a router.
              # A packet has to pass every table, so Docker's own rules cannot undo a refusal here,
              # and accepting it here does not skip Docker's rules.
              # See: https://docs.docker.com/engine/network/firewall-nftables/
              nftables.tables.forward-policy = {
                family = "inet";
                content = ''
                  chain forward {
                    type filter hook forward priority filter - 10; policy accept;

                    ct state { established, related } accept
                    iifname ${containerInterfaces} oifname ${containerInterfaces} accept comment "Docker separates its networks itself"
                    ${lib.optionalString cfg.blockPrivateNetworks "iifname ${containerInterfaces} jump from-containers"}
                    ${lib.optionalString cfg.blockPublishedPorts "oifname ${containerInterfaces} jump to-containers"}
                    iifname ${containerInterfaces} accept
                    oifname ${containerInterfaces} accept
                    ${lib.optionalString (firewall.forwardingInterfaces != []) "iifname { ${lib.concatMapStringsSep ", " (name: ''"${name}"'') firewall.forwardingInterfaces} } accept"}
                    ${logRefused "refused to route"}
                    drop
                  }

                  chain from-containers {
                    meta l4proto { tcp, udp } th dport 53 accept comment "The DNS server can be the router or Tailscale"
                    ${lib.concatMapStringsSep "\n  " (
                      destination: "${
                        if lib.hasInfix ":" destination.address
                        then "ip6"
                        else "ip"
                      } daddr ${destination.address} tcp dport ${toString destination.port} accept"
                    )
                    cfg.allowedPrivateDestinations}
                    ip daddr ${privateIpv4} goto refuse-private
                    ip6 daddr ${privateIpv6} goto refuse-private
                  }

                  chain refuse-private {
                    ${logRefused "refused from container"}
                    reject with icmpx admin-prohibited
                  }

                  chain to-containers {
                    ${lib.optionalString (cfg.reachablePublishedPorts != []) ''
                    ip saddr ${topology.homeNetwork} ct original proto-dst { ${ports} } accept
                    iifname "${config.services.tailscale.interfaceName}" ct original proto-dst { ${ports} } accept
                  ''}
                    ${logRefused "refused to container"}
                    drop
                  }
                '';
              };
            };
          };
        };
      };
    }
  ];

  # Load the generated rules in network namespaces and try real connections.
  perSystem = {
    pkgs,
    system,
    ...
  }: {
    checks = lib.optionalAttrs (system == "x86_64-linux") {
      firewall-rules = import ../../../tests/firewall-rules.nix {
        inherit lib pkgs;
        inherit (inputs) self;
      };
    };
  };
}
