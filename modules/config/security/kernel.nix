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
            # algif_hash and algif_skcipher are part of the same interface, but Bluetooth (BlueZ)
            # still needs them. Block them too once BlueZ does its own crypto. Until then, Linux 7.3
            # limits which algorithms they offer.
            # See: https://docs.kernel.org/admin-guide/sysctl/crypto.html#af-alg-restrict

            # Authenticated encryption through AF_ALG sockets.
            # Blocked because the kernel developers call AF_ALG insecure and deprecated, and it
            # keeps getting vulnerabilities. Programs use their own crypto libraries instead.
            # See: https://docs.kernel.org/crypto/userspace-if.html
            "algif_aead"
            # Random numbers through AF_ALG sockets.
            # Blocked because it is part of the same insecure, deprecated AF_ALG interface.
            # Programs use getrandom() instead.
            # See: https://docs.kernel.org/crypto/userspace-if.html
            "algif_rng"

            # ====================================
            # Network protocols
            # ====================================
            # Asynchronous Transfer Mode, for ATM network cards.
            # Blocked because this host has no ATM card, so it is only extra code to attack.
            # See: https://docs.kernel.org/networking/atm.html
            "atm"
            # Multiplexing for GSM modems on a serial port.
            # Blocked because this host has no such modem, and a bug in it let local users become
            # root (CVE-2023-6546).
            # See: https://docs.kernel.org/driver-api/tty/n_gsm.html
            "n_gsm"
            # HDLC framing for synchronous serial adapters.
            # Blocked because this host has no such adapter, and a bug in it let local users
            # become root (CVE-2017-2636).
            # See: https://github.com/torvalds/linux/blob/v7.3/drivers/tty/n_hdlc.c
            "n_hdlc"
            # Reliable Datagram Sockets, for InfiniBand and database clusters.
            # Blocked because nothing here uses it, and a bug in it let local users become root
            # (CVE-2010-3904).
            # See: https://docs.kernel.org/networking/rds.html
            "rds"
            # Stream Control Transmission Protocol, mostly used in telecoms.
            # Blocked because nothing here uses it, and a bug in it could let an unprivileged
            # program become root (CVE-2021-23133).
            # See: https://docs.kernel.org/networking/sctp.html
            "sctp"
            # Transparent Inter Process Communication, for server clusters.
            # Blocked because this host is not in a cluster, and bugs in it could be attacked over
            # the network (CVE-2021-43267, CVE-2022-0435).
            # See: https://docs.kernel.org/networking/tipc.html
            "tipc"

            # ====================================
            # Filesystems
            # ====================================
            # Read-only filesystem for small embedded systems.
            # Blocked because nothing here uses it, and mounting a crafted disk would run its
            # contents through rarely used kernel code.
            # See: https://docs.kernel.org/filesystems/cramfs.html
            "cramfs"
            # Classic Mac OS disks.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # See: https://docs.kernel.org/filesystems/hfs.html
            "hfs"
            # Mac OS Extended disks. Remove this to read one on this host.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # See: https://docs.kernel.org/filesystems/hfsplus.html
            "hfsplus"
            # Raw flash chips in embedded devices.
            # Blocked because this host has no raw flash chips, so it is only extra code to attack.
            # See: https://github.com/torvalds/linux/blob/v7.3/fs/jffs2/Kconfig
            "jffs2"
            # Disks from the Minix operating system.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # See: https://github.com/torvalds/linux/blob/v7.3/fs/minix/Kconfig
            "minix"
            # Disks from QNX 4, an operating system for embedded devices.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # See: https://github.com/torvalds/linux/blob/v7.3/fs/qnx4/Kconfig
            "qnx4"
            # Disks from QNX 6.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # See: https://docs.kernel.org/filesystems/qnx6.html
            "qnx6"
            # Disks from BSD and older Unix systems. This is not the UFS flash storage in phones.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # See: https://docs.kernel.org/admin-guide/ufs.html
            "ufs"
            # SMB file server inside the kernel. Mounting SMB shares uses cifs instead.
            # Blocked because this host shares no folders, and a bug in a file server inside the
            # kernel exposes the whole system (for example CVE-2022-47939).
            # See: https://docs.kernel.org/filesystems/smb/ksmbd.html
            "ksmbd"

            # ====================================
            # Devices
            # ====================================
            # FireWire, which gives connected devices direct memory access.
            # Blocked because this host has no FireWire devices, and a malicious one could read or
            # change memory.
            # See: https://github.com/torvalds/linux/blob/v7.3/drivers/firewire/Kconfig
            "firewire_core"
            # Virtual video driver for testing.
            # Blocked because only driver developers need it, and a bug in it let local users
            # become root (CVE-2019-18683).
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
              # Off because nothing here needs it, and a bug in it let a virtual machine get
              # around the host's protections (CVE-2021-29657).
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
              # Only root can use io_uring, a fast way to read and write files and network data.
              # Limited because it has had many kernel bugs. Programs fall back to slower calls. Remove
              # this if one does not.
              # See: https://docs.kernel.org/admin-guide/sysctl/kernel.html#io-uring-disabled
              "kernel.io_uring_disabled" = 1;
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
              # Terminals
              # ====================================
              # Only root can load line disciplines, the drivers that programs attach to serial lines
              # and terminals. The normal terminal driver is built in and keeps working.
              # See: https://github.com/torvalds/linux/blob/v7.3/drivers/tty/Kconfig
              "dev.tty.ldisc_autoload" = 0;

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
              # The same for interfaces that already exist when these settings are applied. For IPv6
              # the kernel only looks at the interface's own value, never at `all`.
              # See: https://www.freedesktop.org/software/systemd/man/latest/sysctl.d.html
              "net.ipv6.conf.*.accept_redirects" = 0;
            };

            # Stops editing the kernel command line from the boot menu.
            loader.systemd-boot.editor = false;
          };

          # Forget which modules ksmbd wants loaded first, because modprobe ignores the `install`
          # line of a module that has such a list. This needs its own file: modprobe uses the first
          # list it finds, and the kernel's own modules.softdep sorts before nixos.conf.
          # See: https://github.com/kmod-project/kmod/blob/v31/libkmod/libkmod-module.c#L1206
          environment.etc."modprobe.d/ksmbd.conf".text = "softdep ksmbd pre:\n";

          # Blocks kexec and hibernation. This host only suspends.
          security.protectKernelImage = true;
        };
      };
    }
  ];
}
