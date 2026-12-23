# Kernel hardening: switch off kernel features this host does not use.
#
# Unprivileged user namespaces stay on, because Steam and browser sandboxes need
# them. Kernel lockdown and lockKernelModules stay off, because the NVIDIA module
# is unsigned and docks, controllers and VPNs load modules on demand.
_: {
  repository.features = [
    {
      nixos = {
        targets = ["gayming"];
        module = {
          lib,
          pkgs,
          ...
        }: let
          blockedModules = [
            # ====================================
            # Kernel crypto for user space
            # ====================================
            # Authenticated encryption through AF_ALG sockets.
            # algif_hash and algif_skcipher stay available: BlueZ and cryptsetup use them.
            # See: https://docs.kernel.org/crypto/userspace-if.html
            "algif_aead"
            # Random numbers through AF_ALG sockets. Programs use getrandom() instead.
            # See: https://docs.kernel.org/crypto/userspace-if.html
            "algif_rng"

            # ====================================
            # Network protocols
            # ====================================
            # Asynchronous Transfer Mode, for ATM network cards.
            # See: https://docs.kernel.org/networking/atm.html
            "atm"
            # HDLC framing for synchronous serial adapters.
            # See: https://github.com/torvalds/linux/blob/v7.3/drivers/tty/n_hdlc.c
            "n_hdlc"
            # Reliable Datagram Sockets, for InfiniBand and database clusters.
            # See: https://docs.kernel.org/networking/rds.html
            "rds"
            # Stream Control Transmission Protocol, mostly used in telecoms.
            # See: https://docs.kernel.org/networking/sctp.html
            "sctp"
            # Transparent Inter Process Communication, for server clusters.
            # See: https://docs.kernel.org/networking/tipc.html
            "tipc"

            # ====================================
            # Filesystems
            # ====================================
            # Read-only filesystem for small embedded systems.
            # See: https://docs.kernel.org/filesystems/cramfs.html
            "cramfs"
            # Classic Mac OS disks.
            # See: https://docs.kernel.org/filesystems/hfs.html
            "hfs"
            # Mac OS Extended disks. Remove this to read one on this host.
            # See: https://docs.kernel.org/filesystems/hfsplus.html
            "hfsplus"
            # Raw flash chips in embedded devices.
            # See: https://github.com/torvalds/linux/blob/v7.3/fs/jffs2/Kconfig
            "jffs2"
            # SMB file server inside the kernel. Mounting SMB shares uses cifs instead.
            # See: https://docs.kernel.org/filesystems/smb/ksmbd.html
            "ksmbd"

            # ====================================
            # Devices
            # ====================================
            # FireWire, which gives connected devices direct memory access.
            # See: https://github.com/torvalds/linux/blob/v7.3/drivers/firewire/Kconfig
            "firewire_core"
            # Virtual video driver for testing.
            # See: https://docs.kernel.org/admin-guide/media/vivid.html
            "vivid"
          ];
        in {
          boot = {
            # `install` also stops modprobe from loading a module by name.
            # blacklistedKernelModules only stops loading by alias.
            extraModprobeConfig =
              lib.concatMapStrings (name: "install ${name} ${pkgs.coreutils}/bin/false\n") blockedModules
              # Virtual machines cannot run virtual machines of their own.
              # See: https://docs.kernel.org/virt/kvm/x86/running-nested-guests.html
              + "options kvm_amd nested=0\n";

            kernelParams = [
              # ====================================
              # Memory
              # ====================================
              # Clear memory when it is handed out, so old data does not leak.
              # See: https://docs.kernel.org/admin-guide/kernel-parameters.html
              "init_on_alloc=1"
              # Randomize the order in which free memory pages are handed out.
              # See: https://docs.kernel.org/admin-guide/kernel-parameters.html
              "page_alloc.shuffle=1"
              # Keep kernel caches separate, so an overflow in one reaches fewer others.
              # See: https://docs.kernel.org/admin-guide/kernel-parameters.html
              "slab_nomerge"

              # ====================================
              # Devices and legacy calls
              # ====================================
              # Withdraw a device's memory access immediately after use, not in batches.
              # See: https://docs.kernel.org/admin-guide/kernel-parameters.html
              "iommu.strict=1"
              # Remove the fixed-address system calls that only very old programs use.
              # See: https://docs.kernel.org/admin-guide/kernel-parameters.html
              "vsyscall=none"
            ];

            kernel.sysctl = {
              # ====================================
              # Files in shared folders
              # ====================================
              # Do not let a program open another user's named pipe in a folder like /tmp
              # when it meant to create a new file.
              # See: https://docs.kernel.org/admin-guide/sysctl/fs.html#protected-fifos
              "fs.protected_fifos" = 2;
              # The same protection for regular files.
              # See: https://docs.kernel.org/admin-guide/sysctl/fs.html#protected-regular
              "fs.protected_regular" = 2;

              # ====================================
              # Kernel information and debugging
              # ====================================
              # Only root can read the kernel log.
              # See: https://docs.kernel.org/admin-guide/sysctl/kernel.html#dmesg-restrict
              "kernel.dmesg_restrict" = 1;
              # Hide kernel memory addresses from everyone, including root.
              # See: https://docs.kernel.org/admin-guide/sysctl/kernel.html#kptr-restrict
              "kernel.kptr_restrict" = 2;
              # Allow only the keyboard functions, such as Alt+SysRq+K, which kills every
              # program on the current console.
              # See: https://docs.kernel.org/admin-guide/sysrq.html
              "kernel.sysrq" = 4;
              # A program can only debug the programs it started.
              # See: https://docs.kernel.org/admin-guide/LSM/Yama.html
              "kernel.yama.ptrace_scope" = 1;

              # ====================================
              # BPF
              # ====================================
              # Only privileged programs can load BPF. Stays set until the next reboot.
              # See: https://docs.kernel.org/admin-guide/sysctl/kernel.html#unprivileged-bpf-disabled
              "kernel.unprivileged_bpf_disabled" = 1;
              # Harden compiled BPF code for all users, at some cost in speed.
              # See: https://docs.kernel.org/admin-guide/sysctl/net.html#bpf-jit-harden
              "net.core.bpf_jit_harden" = 2;

              # ====================================
              # ICMP redirects
              # ====================================
              # Do not let other devices on the network change this host's IPv4 routes.
              # `all` covers the host and `default` covers interfaces added later.
              # See: https://docs.kernel.org/networking/ip-sysctl.html
              "net.ipv4.conf.all.accept_redirects" = 0;
              # The same for new interfaces.
              # See: https://docs.kernel.org/networking/ip-sysctl.html
              "net.ipv4.conf.default.accept_redirects" = 0;
              # Do not send redirects. This host is not a router for other devices.
              # See: https://docs.kernel.org/networking/ip-sysctl.html
              "net.ipv4.conf.all.send_redirects" = 0;
              # The same for new interfaces.
              # See: https://docs.kernel.org/networking/ip-sysctl.html
              "net.ipv4.conf.default.send_redirects" = 0;
              # Do not let other devices on the network change this host's IPv6 routes.
              # See: https://docs.kernel.org/networking/ip-sysctl.html
              "net.ipv6.conf.all.accept_redirects" = 0;
              # The same for new interfaces.
              # See: https://docs.kernel.org/networking/ip-sysctl.html
              "net.ipv6.conf.default.accept_redirects" = 0;
            };

            # Stops editing the kernel command line from the boot menu.
            loader.systemd-boot.editor = false;
          };

          # Blocks kexec and hibernation. This host only suspends.
          security.protectKernelImage = true;
        };
      };
    }
  ];
}
