{
  lib,
  self,
}: let
  topology = import ../lib/ai/topology.nix;
  hosts = lib.getAttrs ["gayming" "rwslaptop"] self.nixosConfigurations;
  portOptions = ["allowedTCPPorts" "allowedTCPPortRanges" "allowedUDPPorts" "allowedUDPPortRanges"];
  nonEmpty = lib.filterAttrs (_: value: value != []);
  linesOf = text: builtins.filter (line: line != "") (map lib.trim (lib.splitString "\n" text));

  # Everything that can let traffic in, other than programs that change the rules at run time.
  policyOf = {config, ...}: let
    inherit (config.networking) firewall nftables;
  in {
    enabled = firewall.enable && nftables.enable && firewall.backend == "nftables";
    inherit (firewall) trustedInterfaces checkReversePath extraForwardRules extraReversePathFilterRules;
    ports = lib.filterAttrs (_: ports: ports != {}) (
      lib.mapAttrs (_: interface: nonEmpty (lib.getAttrs portOptions interface)) firewall.allInterfaces
    );
    rules = lib.sort lib.lessThan (builtins.filter (lib.hasSuffix " accept") (linesOf firewall.extraInputRules));
    otherRules = builtins.filter (line: !lib.hasSuffix " accept" line) (linesOf firewall.extraInputRules);
    tables = builtins.attrNames (lib.filterAttrs (_: table: table.enable) nftables.tables);
    inherit (config.myConfig.security.firewall) forwardingInterfaces;
    inherit (nftables) ruleset rulesetFile;
  };
  policy = {
    enabled = true;
    trustedInterfaces = ["lo"];
    checkReversePath = "loose";
    extraForwardRules = "";
    extraReversePathFilterRules = "";
    # DNS for containers on rootful Podman's own networks.
    ports."podman*" = {
      allowedTCPPorts = [53];
      allowedUDPPorts = [53];
    };
    rules = [];
    otherRules = [''meta pkttype host tcp flags syn / fin,syn,rst,ack limit rate 10/minute burst 20 packets log level info prefix "refused connection: "''];
    forwardingInterfaces = [];
    tables = ["forward-policy" "nixos-fw"];
    ruleset = "";
    rulesetFile = null;
  };

  forwardRules = host: settings:
    linesOf
    (host.extendModules {
      modules = [{myConfig.security.firewall = settings;}];
    }).config.networking.nftables.tables.forward-policy.content;
in {
  # If one of the next two fails, a module opened something. If that is intended, update
  # docs/firewall.md too.
  testGaymingOpensOnlyKnownPorts = {
    expr = policyOf hosts.gayming;
    expected = lib.recursiveUpdate policy {
      ports.tailscale0.allowedTCPPorts = [22];
      rules = [
        ''iifname "br-*" tcp dport ${toString topology.basalt.port} accept''
        "ip saddr ${topology.homeNetwork} tcp dport 22 accept"
        "ip saddr ${topology.homeNetwork} tcp dport ${toString topology.basalt.port} accept"
      ];
    };
  };
  testLaptopOpensNoPorts = {
    expr = policyOf hosts.rwslaptop;
    expected = policy;
  };
  # The home network's IPv6 range comes from the provider and can change, so home rules are for
  # IPv4 only. Rules for an interface cover both. A rule for "ip6 saddr" would be new.
  testHomeRulesAreIpv4Only = {
    expr =
      lib.mapAttrs (_: host: builtins.filter (lib.hasPrefix "ip6 ") (policyOf host).rules) hosts;
    expected = {
      gayming = [];
      rwslaptop = [];
    };
  };
  # Nothing in this repository publishes a port to other machines, so refusing them breaks nothing.
  testContainersPublishOnLoopbackOnly = {
    expr = {
      oci = lib.mapAttrs (_: host:
        builtins.filter (port: !lib.hasPrefix "127.0.0.1:" port) (
          lib.concatMap (container: container.ports) (builtins.attrValues host.config.virtualisation.oci-containers.containers)
        ))
      hosts;
      compose = builtins.match ".*\n    ports:\n      - \"127\\.0\\.0\\.1:[^\n]*\n    depends_on:.*" (builtins.readFile ../docker/stacks/bifrost/compose.yml) != null;
    };
    expected = {
      oci = {
        gayming = [];
        rwslaptop = [];
      };
      compose = true;
    };
  };
  testContainersAreRestrictedByDefault = {
    expr = lib.mapAttrs (_: host: {inherit (host.config.myConfig.security.firewall.containers) blockPublishedPorts blockPrivateNetworks reachablePublishedPorts;}) hosts;
    expected = lib.genAttrs ["gayming" "rwslaptop"] (_: {
      blockPublishedPorts = true;
      blockPrivateNetworks = true;
      reachablePublishedPorts = [];
    });
  };
  testExtraDestinationKeepsBasalt = {
    expr = let
      lines = forwardRules hosts.rwslaptop {
        containers.allowedPrivateDestinations = [
          {
            address = "fd00::1";
            port = 443;
          }
        ];
      };
    in
      map (line: builtins.elem line lines) [
        "ip daddr ${topology.gayming.address} tcp dport ${toString topology.basalt.port} accept"
        "ip6 daddr fd00::1 tcp dport 443 accept"
      ];
    expected = [true true];
  };
  testForwardingInterfacesAreAdded = {
    expr = builtins.elem ''iifname { "vm-*" } accept'' (forwardRules hosts.gayming {forwardingInterfaces = ["vm-*"];});
    expected = true;
  };
}
