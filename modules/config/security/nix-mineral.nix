# https://nix-community.github.io/nix-mineral/
{inputs, ...}: {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module = {config, ...}: {
          imports = [inputs.nix-mineral.nixosModules.nix-mineral];

          nix-mineral = {
            enable = true;
            # Later presets win when desktop compatibility and CIS overlap.
            preset = ["cis" "compatibility"];

            # The installer and impermanence own the mounts and executable paths.
            filesystems.enable = false;

            # Compatibility turns off all module restrictions. Keep the upstream
            # groups, with exceptions for the hardware and filesystems we use.
            kernel-modules = {
              enable = true;
              disable = {
                # BlueZ still needs these AF_ALG interfaces.
                af_alg = false;
                algif_hash = false;
                algif_skcipher = false;

                # Unused serial driver and disk formats outside the upstream groups.
                n_gsm = true;
                qnx4 = true;
                qnx6 = true;

                thunderbolt-related = false; # Dock and laptop suspend.
                squashfs = false; # Compressed application images.
              };
            };

            settings = {
              # Keep automatic Bluetooth adapter startup.
              etc.harden-bluetooth = false;

              kernel = {
                cpu-mitigations = "smt-on"; # Keep CPU threads available.
                slab-debug = false; # Avoid allocator debugging overhead.
                sysrq = "sak"; # Preserve Alt+SysRq+K.
              };

              network = {
                rp-filter = !config.services.tailscale.enable; # Asymmetric VPN routes.
                ip-forwarding = true; # Let container engines manage forwarding.
                tcp-sack = true; # Recover from packet loss efficiently.
                random-mac = false; # Keep DHCP reservations stable.
              };
            };
          };

          # Buffer early boot events until auditd can drain the queue.
          security.audit.backlogLimit = 8192;

          # CIS locks the running rules until reboot. Restarting the loader
          # during a switch would ask the kernel to replace immutable rules.
          systemd.services.audit-rules-nixos.restartIfChanged = false;

          # Keep Git object checks but check out symlinks as links.
          programs.git.config.core.symlinks = true;

          # Allow privileged io_uring users. Upstream disables it for everyone.
          boot.kernel.sysctl."kernel.io_uring_disabled" = 1;

          # Also cover interfaces that existed before sysctl set the IPv6 defaults.
          boot.kernel.sysctl."net.ipv6.conf.*.accept_redirects" = 0;

          # A soft dependency takes precedence over the generated install rule.
          # The empty list must precede the kernel's own modules.softdep.
          environment.etc."modprobe.d/ksmbd.conf".text = "softdep ksmbd pre:\n";
        };
      };
    }
  ];
}
