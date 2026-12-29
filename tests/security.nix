{
  lib,
  self,
  includeSystemEvaluation ? true,
}: let
  inherit (self.nixosConfigurations.gayming) config;
  laptop = self.nixosConfigurations.rwslaptop.config;
  topology = import ../lib/ai/topology.nix;
  both = value: [value value];
  onBoth = f: map f [config laptop];
  isBlocked = host: let
    rules = host.environment.etc."modprobe.d/nix-mineral_disable-kmodules.conf".text;
    lines = lib.splitString "\n" (rules + "\n" + host.boot.extraModprobeConfig);
  in
    name: lib.any (lib.hasPrefix "install ${name} ") lines;
in
  {
    testCisHardening = {
      expr = onBoth (host: {
        apparmor = host.security.apparmor.enable;
        audit = host.security.audit.enable;
        restartAuditRules = host.systemd.services.audit-rules-nixos.restartIfChanged;
        backlog = host.security.audit.backlogLimit;
        bootBacklog = lib.elem "audit_backlog_limit=8192" host.boot.kernelParams;
        auditd = host.security.auditd.enable;
        timeout = lib.hasInfix "TMOUT=900" host.environment.shellInit;
        umask = lib.hasInfix "umask 027" host.environment.shellInit;
      });
      expected = both {
        apparmor = true;
        audit = "lock";
        restartAuditRules = false;
        backlog = 8192;
        bootBacklog = true;
        auditd = true;
        timeout = true;
        umask = true;
      };
    };
    testCisSshRestrictions = {
      expr = {
        inherit (config.services.openssh.settings) MaxAuthTries PermitRootLogin X11Forwarding;
        forwardingDisabled = lib.hasInfix "AllowTcpForwarding no" config.services.openssh.extraConfig;
      };
      expected = {
        MaxAuthTries = 4;
        PermitRootLogin = "no";
        X11Forwarding = false;
        forwardingDisabled = true;
      };
    };
    testGitChecksObjectsAndPreservesSymlinks = {
      expr =
        onBoth (host: let
          git = builtins.head host.programs.git.config;
        in [git.core.symlinks git.fetch.fsckobjects git.receive.fsckobjects git.transfer.fsckobjects]);
      expected = both [true true true true];
    };
    testKsmbdSoftDependencyIsCleared = {
      expr = onBoth (host: host.environment.etc."modprobe.d/ksmbd.conf".text);
      expected = both "softdep ksmbd pre:\n";
    };
    testNestedVirtualizationIsOff = {
      expr = lib.elem "options kvm_amd nested=0" (lib.splitString "\n" config.boot.extraModprobeConfig);
      expected = true;
    };
    testKernelSysctls = let
      policy = {
        "dev.tty.ldisc_autoload" = "0";
        "kernel.io_uring_disabled" = "1";
        "kernel.kexec_load_disabled" = "1";
        "kernel.kptr_restrict" = "2";
        "kernel.unprivileged_bpf_disabled" = "1";
        "kernel.yama.ptrace_scope" = "1";
        "net.ipv6.conf.*.accept_redirects" = "0";
        "net.ipv6.conf.default.max_addresses" = "1";
        "net.ipv6.conf.default.accept_ra" = "0";
        "net.ipv6.conf.default.router_solicitations" = "0";
        "net.ipv6.conf.default.dad_transmits" = "0";
      };
    in {
      expr = onBoth (host: lib.mapAttrs (name: _: toString host.boot.kernel.sysctl.${name}) policy);
      expected = both policy;
    };
    testDesktopCompatibility = {
      expr = onBoth (host: {
        inherit (host.nix-mineral.settings.network) ip-forwarding tcp-sack;
        inherit (host.nix-mineral.settings.system) multilib;
        mounts = host.nix-mineral.filesystems.enable;
      });
      expected = both {
        ip-forwarding = true;
        tcp-sack = true;
        multilib = true;
        mounts = false;
      };
    };
    testTailscaleAllowsAsymmetricRoutes = {
      expr = config.nix-mineral.settings.network.rp-filter;
      expected = false;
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
      expr = onBoth (host: host.boot.loader.systemd-boot.editor);
      expected = both false;
    };
    testKernelImageIsProtected = {
      expr = config.security.protectKernelImage;
      expected = true;
    };
  }
  # Expanding module groups fetches the pinned secureblue list. Only the
  # outer evaluator has network access, just like the full host checks.
  // lib.optionalAttrs includeSystemEvaluation {
    testUnusedKernelModulesAreBlocked = {
      expr = onBoth (host: builtins.filter (name: !(isBlocked host name)) ["9p" "9pnet" "9pnet_virtio" "cifs" "algif_aead" "firewire_core" "joydev" "ksmbd" "minix" "n_gsm" "qnx4" "qnx6" "rds" "sctp" "tipc" "ufs"]);
      expected = both [];
    };
    testDesktopModulesStayAvailable = {
      expr = onBoth (host: builtins.filter (isBlocked host) ["af_alg" "algif_hash" "algif_skcipher" "btusb" "atkbd" "psmouse" "usbhid" "hid_generic" "thunderbolt"]);
      expected = both [];
    };
  }
