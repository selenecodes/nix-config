{
  forHosts,
  lib,
}:
forHosts "all" ({
  config,
  host,
  name,
  home,
  ...
}: let
  topology = import ../../lib/ai/topology.nix;
  options = (host.options.home-manager.users.type.getSubOptions []).myConfig.ssh;
in
  {
    # This test tests the local SSH agent to ensure remote sessions can retain forwarded
    # credentials.
    testIdentityAgentIsScopedToLocalSessions = {
      expr = home.programs.ssh.settings."Match host * exec \"test -z $SSH_CONNECTION\"".data.identityAgent;
      expected = home.myConfig.ssh.identityAgent;
    };
    # This test tests agent selection to ensure an unset socket is valid and lists are rejected.
    testIdentityAgentDefaultsToNullAndRejectsLists = {
      expr = [options.identityAgent.default (options.identityAgent.type.check [])];
      expected = [null false];
    };
  }
  // lib.optionalAttrs (name == "gayming") {
    # This test tests SSH authentication to ensure root and interactive password logins stay
    # blocked.
    testSshDisablesRootPasswordAndKeyboardAuthentication = {
      expr = lib.getAttrs ["PermitRootLogin" "PasswordAuthentication" "KbdInteractiveAuthentication" "AllowUsers"] config.services.openssh.settings;
      expected = {
        PermitRootLogin = "no";
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        AllowUsers = [config.myConfig.user.name];
      };
    };
    # This test tests SSH firewall scope to ensure public interfaces do not receive a login
    # exception.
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
  })
