# Loads each host's generated firewall in network namespaces and makes real connections.
# Needs no virtual machine:
#   nix build .#checks.x86_64-linux.firewall-rules --print-build-logs
{
  lib,
  pkgs,
  self,
}: let
  topology = import ../lib/ai/topology.nix;
  inherit (self.nixosConfigurations) gayming rwslaptop;

  # `nixos-rebuild` loads the same tables, plus commands that remove the previous ones.
  rulesFor = config:
    lib.concatStrings (lib.mapAttrsToList (_: table: ''
      table ${table.family} ${table.name} {
      ${table.content}
      }
    '') (lib.filterAttrs (_: table: table.enable) config.networking.nftables.tables));
  withSettings = host: settings:
    (host.extendModules {
      modules = [{myConfig.security.firewall = settings;}];
    }).config;

  reachable.containers.reachablePublishedPorts = [3000];
  # Shows that the refusals come from forward-policy and not from the test network.
  off = {
    forwardingInterfaces = ["lan0" "tailscale*"];
    containers = {
      blockPublishedPorts = false;
      blockPrivateNetworks = false;
    };
  };
  scenarios = {
    gayming-default = gayming.config;
    gayming-reachable = withSettings gayming reachable;
    gayming-off = withSettings gayming off;
    rwslaptop-default = rwslaptop.config;
    rwslaptop-reachable = withSettings rwslaptop reachable;
  };
in
  pkgs.runCommand "firewall-rules" {
    nativeBuildInputs = with pkgs; [iproute2 nftables socat util-linux];
  } ''
    ${lib.concatStrings (lib.mapAttrsToList (name: config: ''
        echo "== ${name}"
        unshare --map-root-user --net --mount ${pkgs.bash}/bin/bash ${./firewall-rules.sh} ${name} ${pkgs.writeText "${name}.nft" (rulesFor config)} ${topology.gayming.address}
      '')
      scenarios)}
    touch $out
  ''
