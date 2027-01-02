{
  lib,
  self,
  nativeHosts,
  includeSystemEvaluation ? true,
}: let
  inherit (self.nixosConfigurations.gayming) config;
  laptop = self.nixosConfigurations.rwslaptop.config;
  both = value: [value value];
  onBoth = f: map f [config laptop];
  isBlocked = host: let
    rules = host.environment.etc."modprobe.d/nix-mineral_disable-kmodules.conf".text;
    lines = lib.splitString "\n" (rules + "\n" + host.boot.extraModprobeConfig);
  in
    name: lib.any (lib.hasPrefix "install ${name} ") lines;
in
  lib.optionalAttrs (nativeHosts self.nixosConfigurations != {}) ({
      # This test tests the AppArmor, audit and shell settings of both NixOS hosts to ensure the
      # chosen CIS protections stay on and the locked audit rules are not restarted during a switch.
      testCisPresetEnablesAuditingAndShellLimits = {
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
      # This test tests the SSH server settings of gayming to ensure root cannot log in, guessing is
      # limited and a login cannot be used to forward traffic.
      testSshServerRestrictsLoginsAndForwarding = {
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
      # This test tests the system-wide Git settings of both NixOS hosts to ensure damaged or
      # malicious objects are refused while repositories with symlinks still work.
      testGitChecksReceivedObjectsAndKeepsSymlinks = {
        expr =
          onBoth (host: let
            git = builtins.head host.programs.git.config;
          in [git.core.symlinks git.fetch.fsckobjects git.receive.fsckobjects git.transfer.fsckobjects]);
        expected = both [true true true true];
      };
      # This test tests the modprobe file for ksmbd on both NixOS hosts to ensure the list of modules
      # to load before it stays empty.
      testKsmbdHasNoSoftDependencies = {
        expr = onBoth (host: host.environment.etc."modprobe.d/ksmbd.conf".text);
        expected = both "softdep ksmbd pre:\n";
      };
      # This test tests the sysctls in the configuration of both NixOS hosts to ensure other modules
      # do not weaken the chosen kernel and network protections.
      testKernelSysctlsMatchHardeningPolicy = let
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
      # This test tests the nix-mineral settings that differ from its defaults for a desktop to ensure
      # containers, fast networking, 32-bit programs and the existing mounts keep working.
      testHardeningKeepsDesktopFeaturesEnabled = {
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
      # This test tests the nix-mineral reverse path filter of gayming to ensure Tailscale traffic
      # that returns by another route is not dropped.
      testGaymingTurnsOffReversePathFilter = {
        expr = config.nix-mineral.settings.network.rp-filter;
        expected = false;
      };
      # This test tests the systemd-boot editor of both NixOS hosts to ensure nobody at the keyboard
      # can change the kernel parameters to get around the login.
      testBootMenuEditorIsDisabled = {
        expr = onBoth (host: host.boot.loader.systemd-boot.editor);
        expected = both false;
      };
    }
    # Expanding module groups fetches the pinned secureblue list. Only the
    # outer evaluator has network access, just like the full host checks.
    // lib.optionalAttrs includeSystemEvaluation {
      # This test tests the modprobe rules of both NixOS hosts for modules that they do not need to
      # ensure the kernel cannot load this rarely used code when a program asks for it.
      testUnusedKernelModulesAreBlocked = {
        expr = onBoth (host: builtins.filter (name: !(isBlocked host name)) ["9p" "9pnet" "9pnet_virtio" "cifs" "algif_aead" "firewire_core" "joydev" "ksmbd" "minix" "n_gsm" "qnx4" "qnx6" "rds" "sctp" "tipc" "ufs"]);
        expected = both [];
      };
      # This test tests the modprobe rules of both NixOS hosts for modules that the desktop needs to
      # ensure the block list does not disable Bluetooth, input devices or Thunderbolt.
      testDesktopKernelModulesAreNotBlocked = {
        expr = onBoth (host: builtins.filter (isBlocked host) ["af_alg" "algif_hash" "algif_skcipher" "btusb" "atkbd" "psmouse" "usbhid" "hid_generic" "thunderbolt"]);
        expected = both [];
      };
    })
