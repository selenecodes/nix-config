{
  lib,
  self,
}: let
  inherit (self.nixosConfigurations) gayming rwslaptop;
  hosts = {inherit gayming rwslaptop;};
  onBoth = check: lib.mapAttrs (_: host: check host.config) hosts;
  both = value: lib.mapAttrs (_: _: value) hosts;
  modprobeLines = config: lib.splitString "\n" config.boot.extraModprobeConfig;
  isBlocked = config: name: lib.any (lib.hasPrefix "install ${name} ") (modprobeLines config);
  paramNames = map (param: builtins.head (lib.splitString "=" param));
  optionalParams = ["init_on_free" "debugfs" "lockdown" "intel_iommu"];

  enable = host: names:
    (host.extendModules {
      modules = [{myConfig.security.kernel = lib.genAttrs names (_: {enable = true;});}];
    })
    .config;
  strict = lib.mapAttrs (_: host: enable host ["initOnFree" "disableDebugfs" "lockdown" "lockModules"]) hosts;
in {
  testUnusedModulesAreBlockedOnBothHosts = {
    expr = onBoth (config: builtins.filter (name: !(isBlocked config name)) ["algif_aead" "appletalk" "ax25" "can" "firewire_core" "gfs2" "jfs" "llc2" "rxrpc" "sctp" "tipc" "x25"]);
    expected = both [];
  };
  # Without this file modprobe still loads ksmbd. In nixos.conf the line has no effect.
  testKsmbdHasNoSoftDependencies = {
    expr = onBoth (config: config.environment.etc."modprobe.d/ksmbd.conf".text);
    expected = both "softdep ksmbd pre:\n";
  };
  # Bluetooth, docks, USB disks, network bridges and containers need these.
  testNeededModulesStayAvailable = {
    expr = onBoth (config: builtins.filter (isBlocked config) ["algif_hash" "algif_skcipher" "bridge" "evdi" "exfat" "llc" "nvidia" "overlay" "thunderbolt" "typec_displayport" "usb_storage"]);
    expected = both [];
  };
  testOnlyTheLaptopReadsMacDisks = {
    expr = onBoth (config: isBlocked config "hfsplus");
    expected = {
      gayming = true;
      rwslaptop = false;
    };
  };
  testNestedVirtualizationIsOff = {
    expr = onBoth (config: builtins.filter (lib.hasPrefix "options kvm") (modprobeLines config));
    expected = {
      gayming = ["options kvm_amd nested=0"];
      rwslaptop = ["options kvm_intel nested=0"];
    };
  };
  testSysctlsOnBothHosts = {
    expr = onBoth (config:
      lib.getAttrs [
        "fs.suid_dumpable"
        "kernel.io_uring_disabled"
        "kernel.kexec_load_disabled"
        "kernel.oops_limit"
        "kernel.perf_event_paranoid"
        "net.ipv4.conf.all.accept_redirects"
        "net.ipv4.conf.all.accept_source_route"
        "net.ipv4.tcp_rfc1337"
        "net.ipv6.conf.*.accept_redirects"
        "net.ipv6.conf.all.accept_ra"
        "net.ipv6.conf.all.accept_source_route"
        "net.ipv6.conf.default.accept_ra"
        "net.mptcp.enabled"
      ]
      config.boot.kernel.sysctl);
    expected = both {
      "fs.suid_dumpable" = 0;
      "kernel.io_uring_disabled" = 1;
      "kernel.kexec_load_disabled" = 1;
      "kernel.oops_limit" = 100;
      "kernel.perf_event_paranoid" = 2;
      "net.ipv4.conf.all.accept_redirects" = 0;
      "net.ipv4.conf.all.accept_source_route" = 0;
      "net.ipv4.tcp_rfc1337" = 1;
      "net.ipv6.conf.*.accept_redirects" = 0;
      "net.ipv6.conf.all.accept_ra" = 0;
      "net.ipv6.conf.all.accept_source_route" = -1;
      "net.ipv6.conf.default.accept_ra" = 0;
      "net.mptcp.enabled" = 0;
    };
  };
  # Strict rp_filter breaks Tailscale.
  testReversePathFilterIsLeftAlone = {
    expr = onBoth (config: builtins.filter (lib.hasSuffix ".rp_filter") (builtins.attrNames config.boot.kernel.sysctl));
    expected = both [];
  };
  # The kernel ignores IPv6 router announcements, so NetworkManager has to handle them.
  testNetworkManagerHandlesIpv6Routers = {
    expr = onBoth (config: config.networking.networkmanager.enable);
    expected = both true;
  };
  testMemoryParametersOnBothHosts = {
    expr = onBoth (config: lib.subtractLists config.boot.kernelParams ["hash_pointers=always" "proc_mem.force_override=ptrace"]);
    expected = both [];
  };
  testOnlyGaymingBlocksHibernation = {
    expr = onBoth (config: builtins.elem "nohibernate" config.boot.kernelParams);
    expected = {
      gayming = true;
      rwslaptop = false;
    };
  };
  testStrictOptionsAreOffByDefault = {
    expr = onBoth (config: {
      params = lib.intersectLists optionalParams (paramNames config.boot.kernelParams);
      inherit (config.security) lockKernelModules;
    });
    expected = both {
      params = [];
      lockKernelModules = false;
    };
  };
  testStrictOptionsCanBeEnabled = {
    expr =
      lib.mapAttrs (_: config: {
        params = lib.intersectLists ["init_on_free=1" "debugfs=off" "lockdown=integrity"] config.boot.kernelParams;
        inherit (config.security) lockKernelModules;
        missingModules = lib.subtractLists config.boot.kernelModules ["overlay" "tun" "usb_storage" "thunderbolt" "r8152" "btusb"];
      })
      strict;
    expected = both {
      params = ["init_on_free=1" "debugfs=off" "lockdown=integrity"];
      lockKernelModules = true;
      missingModules = [];
    };
  };
  # Without this kernel, lockdown would refuse the NVIDIA module and leave a black screen.
  testLockdownBootsTheKernelThatTrustsNvidia = {
    expr =
      lib.mapAttrs (_: config: let
        kernel = config.boot.kernelPackages.rebuildImage {inherit (config.system) modulesTree;};
        path = builtins.unsafeDiscardStringContext "${kernel}/bzImage";
      in {
        bootMenu = lib.hasInfix path config.boot.bootspec.writer;
        system = lib.hasInfix "${path} $out/kernel" config.system.systemBuilderCommands;
      })
      strict;
    expected = both {
      bootMenu = true;
      system = true;
    };
  };
  testIntelIommuIsOnlyForTheLaptop = {
    expr = {
      laptop = builtins.elem "intel_iommu=on" (enable rwslaptop ["intelIommu"]).boot.kernelParams;
      gayming = gayming.options.myConfig.security.kernel ? intelIommu;
    };
    expected = {
      laptop = true;
      gayming = false;
    };
  };
}
