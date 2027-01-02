{
  lib,
  self,
  nativeHosts,
}: let
  inherit (self.nixosConfigurations.gayming) config;
  topology = import ../../../../lib/ai/topology.nix;
in
  lib.optionalAttrs (nativeHosts self.nixosConfigurations != {}) {
    testSshIsLimitedToHomeAndTailscale = {
      expr = {
        tailscale = config.networking.firewall.interfaces.tailscale0.allowedTCPPorts;
        home = lib.hasInfix "ip saddr ${topology.homeNetwork} tcp dport 22 accept" config.networking.firewall.extraInputRules;
      };
      expected = {
        tailscale = [22];
        home = true;
      };
    };
  }
