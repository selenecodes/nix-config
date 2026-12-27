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
            preset = ["compatibility"];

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
                joystick-drivers = false; # Game controllers.
                cifs = false; # SMB client. Keep the in-kernel server blocked.
                squashfs = false; # Compressed application images.
                # NixOS VM tests mount the store over virtio-9p.
                "9p" = false;
                "9pnet" = false;
                "9pnet_virtio" = false;
              };
            };

            settings = {
              # Keep Git symlinks and automatic Bluetooth adapter startup.
              etc.harden-gitconfig = false;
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
                # Preserve IPv6 autoconfiguration and temporary addresses.
                max-addresses = false;
                router-advertisements = "on";
                router-solicitations = false;
                neighbor-solicitations = false;
              };
            };
          };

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
