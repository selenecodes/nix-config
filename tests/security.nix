{
  lib,
  self,
}: let
  inherit (self.nixosConfigurations.gayming) config;
  laptop = self.nixosConfigurations.rwslaptop.config;
  topology = import ../lib/ai/topology.nix;
  modprobeLines = lib.splitString "\n" config.boot.extraModprobeConfig;
  isBlocked = name: lib.any (lib.hasPrefix "install ${name} ") modprobeLines;
in {
  testUnusedKernelModulesAreBlocked = {
    expr = builtins.filter (name: !(isBlocked name)) ["algif_aead" "firewire_core" "rds" "sctp" "tipc"];
    expected = [];
  };
  testBluetoothCryptoModulesStayAvailable = {
    expr = builtins.filter isBlocked ["af_alg" "algif_hash" "algif_skcipher"];
    expected = [];
  };
  testNestedVirtualizationIsOff = {
    expr = lib.elem "options kvm_amd nested=0" modprobeLines;
    expected = true;
  };
  testKernelSysctls = {
    expr = lib.getAttrs ["kernel.kptr_restrict" "kernel.unprivileged_bpf_disabled" "kernel.yama.ptrace_scope"] config.boot.kernel.sysctl;
    expected = {
      "kernel.kptr_restrict" = 2;
      "kernel.unprivileged_bpf_disabled" = 1;
      "kernel.yama.ptrace_scope" = 1;
    };
  };
  testNothingIsOpenToEveryNetwork = {
    expr = lib.getAttrs ["allowedTCPPorts" "allowedTCPPortRanges" "allowedUDPPorts" "allowedUDPPortRanges"] config.networking.firewall;
    expected = {
      allowedTCPPorts = [];
      allowedTCPPortRanges = [];
      allowedUDPPorts = [];
      allowedUDPPortRanges = [];
    };
  };
  testBasaltIsLimitedToHomeAndLocalContainers = {
    expr = builtins.filter (lib.hasInfix "dport ${toString topology.basalt.port} ") (lib.splitString "\n" config.networking.firewall.extraInputRules);
    expected = [
      "ip saddr ${topology.homeNetwork} tcp dport ${toString topology.basalt.port} accept"
      ''iifname "br-*" tcp dport ${toString topology.basalt.port} accept''
    ];
  };
  testBifrostRunsAsAnUnprivilegedUser = {
    expr = let
      user = config.users.users.bifrost;
    in {
      inherit (user) extraGroups homeMode isSystemUser linger;
      service = config.systemd.services.bifrost-compose.serviceConfig.User;
      secrets = lib.unique (map (secret: "${secret.owner} ${secret.mode}") (builtins.attrValues config.sops.secrets));
    };
    expected = {
      extraGroups = [];
      homeMode = "0700";
      isSystemUser = true;
      linger = true;
      service = "bifrost";
      secrets = ["bifrost 0400"];
    };
  };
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
  testLaptopAcceptsNoConnections = {
    expr = {
      ssh = laptop.services.openssh.enable;
      inherit (laptop.networking.firewall) allowedTCPPorts allowedUDPPorts;
    };
    expected = {
      ssh = false;
      allowedTCPPorts = [];
      allowedUDPPorts = [];
    };
  };
  testBootMenuEditorIsOff = {
    expr = config.boot.loader.systemd-boot.editor;
    expected = false;
  };
  testKernelImageIsProtected = {
    expr = config.security.protectKernelImage;
    expected = true;
  };
}
