{
  lib,
  gayming,
}: let
  inherit (gayming) config;
  topology = import ../../../../lib/ai/topology.nix;
in {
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
  testOnlyThePrimaryUserCanLogInWithAKey = {
    expr = lib.getAttrs ["AllowUsers" "PasswordAuthentication" "KbdInteractiveAuthentication" "PermitRootLogin"] config.services.openssh.settings;
    expected = {
      AllowUsers = [config.myConfig.user.name];
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };
}
