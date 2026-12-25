# Stricter kernel options. All are off by default, because each one can break or slow something.
#
# Turn one on in the host's own file, for example:
#   myConfig.security.kernel.disableDebugfs.enable = true;
# Then run `just boot <host>` and reboot. Turn on one at a time, so a problem has one cause.
# To go back, pick the previous generation in the boot menu and remove the line.
_: {
  repository.features = [
    {
      nixos = {
        targets = ["gayming" "rwslaptop"];
        module = {
          config,
          lib,
          options,
          ...
        }: let
          cfg = config.myConfig.security.kernel;
          inherit (config.boot.kernelPackages) kernel;
          inherit (config.system.boot.loader) kernelFile;
          # The same kernel, but it also trusts the NVIDIA and DisplayLink modules of this system.
          # Only links the kernel image again, so it does not compile the kernel.
          trustingKernel = config.boot.kernelPackages.rebuildImage {
            inherit (config.system) modulesTree;
          };
        in {
          options.myConfig.security.kernel = {
            initOnFree.enable = lib.mkEnableOption "clearing memory when it is freed";
            disableDebugfs.enable = lib.mkEnableOption "removing the kernel's debug filesystem";
            lockdown.enable = lib.mkEnableOption "kernel lockdown in integrity mode";
            lockModules.enable = lib.mkEnableOption "refusing new kernel modules after startup";
          };

          config = lib.mkMerge [
            (lib.mkIf cfg.initOnFree.enable {
              # Clear memory as soon as it is freed, so secrets do not stay in it. init_on_alloc=1
              # already clears it before the next use. This adds a second pass, which costs speed in
              # games and builds.
              # See: https://docs.kernel.org/admin-guide/kernel-parameters.html
              boot.kernelParams = ["init_on_free=1"];
            })

            (lib.mkIf cfg.disableDebugfs.enable {
              # Remove /sys/kernel/debug, which shows internals of the kernel and drivers to root.
              # Tools that need it, such as powertop and some GPU debuggers, stop working.
              # See: https://docs.kernel.org/admin-guide/kernel-parameters.html
              boot.kernelParams = ["debugfs=off"];
            })

            (lib.mkIf cfg.lockdown.enable {
              # Stop root from changing the running kernel. This blocks hibernation, writing to CPU
              # registers and /dev/mem, and kernel modules that the kernel does not trust.
              # Without Secure Boot, an attacker with root can still replace the kernel on disk.
              # See: https://man7.org/linux/man-pages/man7/kernel_lockdown.7.html
              boot.kernelParams = ["lockdown=integrity"];

              # The normal kernel only trusts its own modules, so NVIDIA and DisplayLink would not
              # load. Start one that trusts them too. The build stops if a module is not signed.
              # See: https://github.com/NixOS/nixpkgs/blob/nixos-unstable/nixos/tests/kernel-module-verification.nix
              system.systemBuilderCommands = lib.mkAfter ''
                ln -sfn ${trustingKernel}/${kernelFile} $out/kernel
              '';
              # systemd-boot reads the kernel from boot.json, so change it there too.
              # See: https://github.com/NixOS/rfcs/blob/master/rfcs/0125-bootspec.md
              boot.bootspec.writer = ''
                ${options.boot.bootspec.writer.default}
                substituteInPlace $out/boot.json \
                  --replace-fail ${kernel}/${kernelFile} ${trustingKernel}/${kernelFile}
              '';
            })

            (lib.mkIf cfg.lockModules.enable {
              # Refuse to load any kernel module once startup is done, until the next reboot.
              # Anything that was not loaded by then does not work. The list below covers what we
              # know of. If something breaks, run `lsmod` before and after using it on a normal boot,
              # and add the new modules here.
              # Check it with `cat /proc/sys/kernel/modules_disabled`. If that is 0, startup was too slow
              # and disable-kernel-module-loading.service failed.
              # Not covered: mounting NFS or SMB shares, and hardware with other drivers.
              # See: https://docs.kernel.org/admin-guide/sysctl/kernel.html#modules-disabled
              security.lockKernelModules = true;

              # Already loaded in time, so not listed: NVIDIA and CUDA (nvidia.nix, which suspend
              # does not unload), evdi for DisplayLink, KVM, and hardware that is always connected.
              boot.kernelModules = [
                # ====================================
                # Containers and VPN
                # ====================================
                # Container disks. Podman starts after the lock.
                "overlay"
                "fuse"
                # Network interfaces for containers, virtual machines, Tailscale and WireGuard.
                "tun"
                "wireguard"
                "vhost_net"
                # Firewall rules that Docker, Podman, Tailscale and NixOS add.
                "nf_conntrack_netlink"
                "nft_chain_nat"
                "nft_compat"
                "nft_ct"
                "nft_fib_inet"
                "nft_limit"
                "nft_log"
                "nft_masq"
                "nft_nat"
                "nft_redir"
                "nft_reject_inet"
                "xt_MASQUERADE"
                "xt_addrtype"
                "xt_comment"
                "xt_conntrack"
                "xt_mark"
                "xt_multiport"
                "xt_tcpudp"

                # ====================================
                # USB storage
                # ====================================
                # USB sticks and disks, and the filesystems that are common on them.
                "usb_storage"
                "uas"
                "sd_mod"
                "exfat"
                "ntfs3"
                "vfat"
                "nls_cp437"
                "nls_iso8859_1"
                "nls_utf8"
                # Encrypted disks.
                "dm_crypt"

                # ====================================
                # Docks, Thunderbolt and USB devices
                # ====================================
                # Thunderbolt, and screens over USB-C.
                "thunderbolt"
                "typec_displayport"
                "ucsi_acpi"
                # Network ports in docks and USB adapters.
                "ax88179_178a"
                "cdc_ether"
                "cdc_ncm"
                "igc"
                "r8152"
                # Keyboards, mice, headsets, webcams, printers and serial devices.
                "cdc_acm"
                "hid_generic"
                "hid_logitech_dj"
                "hid_logitech_hidpp"
                "hid_multitouch"
                "snd_usb_audio"
                "usbhid"
                "usblp"
                "uvcvideo"
                # Game controllers.
                "hid_nintendo"
                "hid_playstation"
                "joydev"
                "uhid"
                "uinput"
                "xpad"

                # ====================================
                # Wireless
                # ====================================
                # Bluetooth, and the kernel crypto that BlueZ uses.
                "algif_hash"
                "algif_skcipher"
                "bnep"
                "btusb"
                "cmac"
                "hidp"
                "rfcomm"
                # Encryption for Wi-Fi.
                "ccm"
                "gcm"

                # ====================================
                # Games
                # ====================================
                # Windows synchronization for Proton.
                "ntsync"
              ];
            })
          ];
        };
      };
    }
    {
      nixos = {
        targets = ["rwslaptop"];
        module = {
          config,
          lib,
          ...
        }: {
          options.myConfig.security.kernel.intelIommu.enable = lib.mkEnableOption "the Intel IOMMU for every device";

          config = lib.mkIf config.myConfig.security.kernel.intelIommu.enable {
            # Limit the memory that every device can reach, not only Thunderbolt devices.
            # The NixOS kernel leaves the Intel IOMMU off, unless the firmware asks for it on a laptop
            # with Thunderbolt, and then it only limits external devices. Off by default because bad
            # firmware can break graphics or suspend. `just security-report` shows the current state.
            # See: https://docs.kernel.org/arch/x86/iommu.html
            boot.kernelParams = ["intel_iommu=on"];
          };
        };
      };
    }
  ];
}
