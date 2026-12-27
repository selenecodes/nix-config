# Kernel hardening: switch off kernel features these hosts do not use.
#
# The first feature is for both NixOS hosts. Settings that depend on one host follow it.
# Stricter options that are off by default are in kernel-optional.nix.
#
# Unprivileged user namespaces stay on, because Steam and browser sandboxes need them.
# Reverse path filtering (rp_filter) is not set, because the strict mode breaks Tailscale.
# Not followed from kernel-hardening-checker: kernel.warn_limit, because drivers also warn about
# harmless problems and the limit would crash the desktop. scripts/security-report.sh lists the rest.
let
  # `install` also stops modprobe from loading a module by name.
  # blacklistedKernelModules only stops loading by alias.
  blockModules = pkgs: map (name: "install ${name} ${pkgs.coreutils}/bin/false\n");
in {
  repository.features = [
    {
      nixos = {
        targets = ["gayming" "rwslaptop"];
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
            # Networking for classic Mac OS.
            # Blocked because nothing here uses it.
            # It is gone from newer kernels, but the laptop kernel still has it.
            # See: https://github.com/torvalds/linux/blob/v6.18/net/appletalk/Kconfig
            "appletalk"
            # Asynchronous Transfer Mode, for ATM network cards.
            # Blocked because these hosts have no ATM card, so it is only extra code to attack.
            # See: https://docs.kernel.org/networking/atm.html
            "atm"
            # Amateur packet radio.
            # Blocked because nothing here uses it. netrom and rose run on top of it.
            # It is gone from newer kernels, but the laptop kernel still has it.
            # See: https://github.com/torvalds/linux/blob/v6.18/Documentation/networking/ax25.rst
            "ax25"
            # Messages to ST-Ericsson phone modems.
            # Blocked because no host has such a modem.
            # It is gone from newer kernels, but the laptop kernel still has it.
            # See: https://github.com/torvalds/linux/blob/v6.18/net/caif/Kconfig
            "caif"
            # Controller Area Network, for cars and industrial machines.
            # Blocked because nothing here uses it, and bugs in it let local users become root
            # (CVE-2010-2959, CVE-2021-3609).
            # See: https://docs.kernel.org/networking/can.html
            "can"
            # Low-power radio networks such as Zigbee, when the kernel itself runs them.
            # Blocked because nothing here uses it. Zigbee USB sticks are serial devices and do not need it.
            # See: https://docs.kernel.org/networking/ieee802154.html
            "ieee802154"
            # Kernel Connection Multiplexor, which sends messages over shared TCP connections.
            # Blocked because nothing here uses it, and any program could load it.
            # See: https://docs.kernel.org/networking/kcm.html
            "kcm"
            # Connections over raw Ethernet frames, for old IBM networks.
            # Blocked because nothing here uses it. The llc module stays available for network bridges.
            # See: https://github.com/torvalds/linux/blob/v7.3/net/llc/Kconfig
            "llc2"
            # Multiplexing for GSM modems on a serial port.
            # Blocked because these hosts have no such modem, and a bug in it let local users become
            # root (CVE-2023-6546).
            # See: https://docs.kernel.org/driver-api/tty/n_gsm.html
            "n_gsm"
            # HDLC framing for synchronous serial adapters.
            # Blocked because these hosts have no such adapter, and a bug in it let local users
            # become root (CVE-2017-2636).
            # See: https://github.com/torvalds/linux/blob/v7.3/drivers/tty/n_hdlc.c
            "n_hdlc"
            # Routing for amateur packet radio.
            # Blocked because nothing here uses it, for the same reason as ax25.
            # See: https://github.com/torvalds/linux/blob/v6.18/net/ax25/Kconfig
            "netrom"
            # Messages to Nokia phone modems.
            # Blocked because no host has such a modem.
            # See: https://docs.kernel.org/networking/phonet.html
            "phonet"
            # Reliable Datagram Sockets, for InfiniBand and database clusters.
            # Blocked because nothing here uses it, and a bug in it let local users become root
            # (CVE-2010-3904).
            # See: https://docs.kernel.org/networking/rds.html
            "rds"
            # Another routing protocol for amateur packet radio.
            # Blocked because nothing here uses it, for the same reason as ax25.
            # See: https://github.com/torvalds/linux/blob/v6.18/net/ax25/Kconfig
            "rose"
            # Remote calls for the AFS network filesystem.
            # Blocked because nothing here uses AFS, and a bug in it let local users become root
            # (CVE-2023-2006).
            # See: https://docs.kernel.org/networking/rxrpc.html
            "rxrpc"
            # Stream Control Transmission Protocol, mostly used in telecoms.
            # Blocked because nothing here uses it, and a bug in it could let an unprivileged
            # program become root (CVE-2021-23133).
            # See: https://docs.kernel.org/networking/sctp.html
            "sctp"
            # Shared Memory Communications, a faster TCP for data center network cards.
            # Blocked because no host has such a card, and any program could load it.
            # See: https://github.com/torvalds/linux/blob/v7.3/net/smc/Kconfig
            "smc"
            # Transparent Inter Process Communication, for server clusters.
            # Blocked because these hosts are not in a cluster, and bugs in it could be attacked over
            # the network (CVE-2021-43267, CVE-2022-0435).
            # See: https://docs.kernel.org/networking/tipc.html
            "tipc"
            # X.25, a wide area network from before the internet.
            # Blocked because nothing here uses it.
            # See: https://docs.kernel.org/networking/x25.html
            "x25"

            # ====================================
            # Filesystems
            # ====================================
            # Read-only filesystem for small embedded systems.
            # Blocked because nothing here uses it, and mounting a crafted disk would run its
            # contents through rarely used kernel code.
            # See: https://docs.kernel.org/filesystems/cramfs.html
            "cramfs"
            # Disks from Acorn computers.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # See: https://docs.kernel.org/filesystems/adfs.html
            "adfs"
            # Disks from Amiga computers.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # See: https://docs.kernel.org/filesystems/affs.html
            "affs"
            # Disks from BeOS.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # See: https://docs.kernel.org/filesystems/befs.html
            "befs"
            # Boot disks from UnixWare.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # See: https://docs.kernel.org/filesystems/bfs.html
            "bfs"
            # Coda, a network filesystem.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # See: https://docs.kernel.org/filesystems/coda.html
            "coda"
            # Disks and CDs from old SGI computers.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # It is gone from newer kernels, but the laptop kernel still has it.
            # See: https://github.com/torvalds/linux/blob/v6.18/fs/efs/Kconfig
            "efs"
            # Disks from SCO UnixWare and other Unix systems with Veritas VxFS.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # It is gone from newer kernels, but the laptop kernel still has it.
            # See: https://github.com/torvalds/linux/blob/v6.18/fs/freevxfs/Kconfig
            "freevxfs"
            # Disks shared by a cluster of servers.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # See: https://github.com/torvalds/linux/blob/v7.3/fs/gfs2/Kconfig
            "gfs2"
            # Classic Mac OS disks.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # See: https://docs.kernel.org/filesystems/hfs.html
            "hfs"
            # Disks from OS/2.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # See: https://docs.kernel.org/filesystems/hpfs.html
            "hpfs"
            # Raw flash chips in embedded devices.
            # Blocked because these hosts have no raw flash chips, so it is only extra code to attack.
            # See: https://github.com/torvalds/linux/blob/v7.3/fs/jffs2/Kconfig
            "jffs2"
            # Disks from IBM's AIX and OS/2, and some old Linux systems.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # See: https://github.com/torvalds/linux/blob/v7.3/fs/jfs/Kconfig
            "jfs"
            # Disks from the Minix operating system.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # See: https://github.com/torvalds/linux/blob/v7.3/fs/minix/Kconfig
            "minix"
            # A Linux filesystem that keeps snapshots of every change.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # See: https://docs.kernel.org/filesystems/nilfs2.html
            "nilfs2"
            # Disks shared by a cluster of servers, from Oracle.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # See: https://docs.kernel.org/filesystems/ocfs2.html
            "ocfs2"
            # Disks from old portable players and video recorders.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # See: https://docs.kernel.org/filesystems/omfs.html
            "omfs"
            # Network filesystem for supercomputers.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # See: https://docs.kernel.org/filesystems/orangefs.html
            "orangefs"
            # Disks from QNX 4, an operating system for embedded devices.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # See: https://github.com/torvalds/linux/blob/v7.3/fs/qnx4/Kconfig
            "qnx4"
            # Disks from QNX 6.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # See: https://docs.kernel.org/filesystems/qnx6.html
            "qnx6"
            # Tiny read-only filesystem for embedded systems.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # See: https://docs.kernel.org/filesystems/romfs.html
            "romfs"
            # Disks from BSD and older Unix systems. This is not the UFS flash storage in phones.
            # Blocked because nothing here uses it, for the same reason as cramfs.
            # See: https://docs.kernel.org/admin-guide/ufs.html
            "ufs"
            # SMB file server inside the kernel. Mounting SMB shares uses cifs instead.
            # Blocked because these hosts share no folders, and a bug in a file server inside the
            # kernel exposes the whole system (for example CVE-2022-47939).
            # See: https://docs.kernel.org/filesystems/smb/ksmbd.html
            "ksmbd"

            # ====================================
            # Devices
            # ====================================
            # FireWire, which gives connected devices direct memory access.
            # Blocked because these hosts have no FireWire devices, and a malicious one could read or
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
          # Forget which modules ksmbd wants loaded first.
          # Needed because modprobe ignores the `install` line of a module that has such a list. The
          # first list wins, so this file has to sort before the kernel's own modules.softdep.
          # See: https://github.com/kmod-project/kmod/blob/v31/libkmod/libkmod-module.c#L1206
          environment.etc."modprobe.d/ksmbd.conf".text = "softdep ksmbd pre:\n";

          boot = {
            extraModprobeConfig = lib.concatStrings (blockModules pkgs blockedModules);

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
              # Start the kernel stack at a random offset in every system call, so an attack cannot
              # rely on where something is. The kernels here already do this by default.
              # See: https://docs.kernel.org/admin-guide/kernel-parameters.html
              "randomize_kstack_offset=on"
              # Never print real memory addresses in kernel messages, not even while debugging memory
              # caches with slab_debug. Otherwise already the default.
              # See: https://docs.kernel.org/admin-guide/kernel-parameters.html
              "hash_pointers=always"
              # Only a debugger can write to read-only memory of another program through /proc/PID/mem.
              # `never` is stricter, but can break breakpoints in debuggers.
              # The gayming kernel already does this by default, the laptop kernel does not.
              # See: https://docs.kernel.org/admin-guide/kernel-parameters.html
              "proc_mem.force_override=ptrace"

              # ====================================
              # Devices and legacy calls
              # ====================================
              # Limit devices to the memory they were given, where the IOMMU is on. Already the default.
              # The Intel IOMMU is not fully on by default, see kernel-optional.nix.
              # See: https://docs.kernel.org/admin-guide/kernel-parameters.html
              "iommu.passthrough=0"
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
              # Users can only make hard links to files that they own or can write to.
              # See: https://docs.kernel.org/admin-guide/sysctl/fs.html#protected-hardlinks
              "fs.protected_hardlinks" = 1;
              # Do not follow another user's symbolic link in a folder like /tmp.
              # See: https://docs.kernel.org/admin-guide/sysctl/fs.html#protected-symlinks
              "fs.protected_symlinks" = 1;

              # ====================================
              # Kernel information and debugging
              # ====================================
              # Only root can read the kernel log.
              # See: https://docs.kernel.org/admin-guide/sysctl/kernel.html#dmesg-restrict
              "kernel.dmesg_restrict" = 1;
              # Do not write a crash dump of programs that run with extra rights, such as sudo,
              # because it can hold passwords. systemd would otherwise save them for root.
              # See: https://docs.kernel.org/admin-guide/sysctl/fs.html#suid-dumpable
              "fs.suid_dumpable" = 0;
              # Do not let root start another kernel from the running one, which would skip the
              # boot loader. Stays set until the next reboot.
              # See: https://docs.kernel.org/admin-guide/sysctl/kernel.html#kexec-load-disabled
              "kernel.kexec_load_disabled" = 1;
              # Only root can measure the kernel with perf. Measuring your own programs still works.
              # 2 is the strictest level these kernels have. 3 only exists in patched kernels, such as
              # Debian's, and does the same as 2 here.
              # See: https://docs.kernel.org/admin-guide/sysctl/kernel.html#perf-event-paranoid
              "kernel.perf_event_paranoid" = 2;
              # Only root can use io_uring, a fast way to read and write files and network data.
              # Limited because it has had many kernel bugs. Programs fall back to slower calls. Remove
              # this if one does not.
              # See: https://docs.kernel.org/admin-guide/sysctl/kernel.html#io-uring-disabled
              "kernel.io_uring_disabled" = 1;
              # Stop the computer after 100 kernel crashes that it survived, instead of 10000. Some
              # attacks need to crash the kernel thousands of times. A single crash changes nothing.
              # See: https://docs.kernel.org/admin-guide/sysctl/kernel.html#oops-limit
              "kernel.oops_limit" = 100;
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
              # Do not let other devices on the network change these hosts' IPv4 routes.
              # `all` covers the host and `default` covers interfaces added later.
              # See: https://docs.kernel.org/networking/ip-sysctl.html
              "net.ipv4.conf.all.accept_redirects" = 0;
              # The same for new interfaces.
              # See: https://docs.kernel.org/networking/ip-sysctl.html
              "net.ipv4.conf.default.accept_redirects" = 0;
              # Do not send redirects. These hosts are not routers for other devices.
              # See: https://docs.kernel.org/networking/ip-sysctl.html
              "net.ipv4.conf.all.send_redirects" = 0;
              # The same for new interfaces.
              # See: https://docs.kernel.org/networking/ip-sysctl.html
              "net.ipv4.conf.default.send_redirects" = 0;
              # Do not let other devices on the network change these hosts' IPv6 routes.
              # See: https://docs.kernel.org/networking/ip-sysctl.html
              "net.ipv6.conf.all.accept_redirects" = 0;
              # The same for new interfaces.
              # See: https://docs.kernel.org/networking/ip-sysctl.html
              "net.ipv6.conf.default.accept_redirects" = 0;
              # The same for interfaces that already exist when these settings are applied. For IPv6
              # the kernel only looks at the interface's own value, never at `all`.
              # See: https://www.freedesktop.org/software/systemd/man/latest/sysctl.d.html
              "net.ipv6.conf.*.accept_redirects" = 0;
              # Do not trust redirects from the default gateway either. Only matters if something
              # turns accept_redirects back on.
              # See: https://docs.kernel.org/networking/ip-sysctl.html
              "net.ipv4.conf.all.secure_redirects" = 0;
              # The same for new interfaces.
              # See: https://docs.kernel.org/networking/ip-sysctl.html
              "net.ipv4.conf.default.secure_redirects" = 0;

              # ====================================
              # Other network traffic
              # ====================================
              # Refuse IPv4 packets in which the sender chose the route, which can get around
              # network limits.
              # See: https://docs.kernel.org/networking/ip-sysctl.html
              "net.ipv4.conf.all.accept_source_route" = 0;
              # The same for new interfaces.
              # See: https://docs.kernel.org/networking/ip-sysctl.html
              "net.ipv4.conf.default.accept_source_route" = 0;
              # Refuse IPv6 packets in which the sender chose the route. 0 would still accept the
              # kind that Mobile IPv6 uses.
              # See: https://docs.kernel.org/networking/ip-sysctl.html
              "net.ipv6.conf.all.accept_source_route" = -1;
              # The same for new interfaces.
              # See: https://docs.kernel.org/networking/ip-sysctl.html
              "net.ipv6.conf.default.accept_source_route" = -1;
              # The kernel itself ignores IPv6 routers that announce themselves. IPv6 at home keeps
              # working, because NetworkManager reads these messages and turns this off for its own
              # interfaces anyway. This covers interfaces that NetworkManager does not manage.
              # See: https://github.com/NetworkManager/NetworkManager/blob/main/src/core/devices/nm-device.c
              "net.ipv6.conf.all.accept_ra" = 0;
              # The same for new interfaces.
              # See: https://docs.kernel.org/networking/ip-sysctl.html
              "net.ipv6.conf.default.accept_ra" = 0;
              # No Multipath TCP, which spreads one connection over several networks.
              # Off because nothing here needs it, and any program could use it to reach extra kernel
              # code. Programs that try it fall back to normal TCP.
              # See: https://docs.kernel.org/networking/mptcp-sysctl.html
              "net.mptcp.enabled" = 0;
              # Keep accepting connections during a flood of fake ones. Already the default.
              # See: https://docs.kernel.org/networking/ip-sysctl.html
              "net.ipv4.tcp_syncookies" = 1;
              # Ignore reset packets for connections that just closed, so a late or fake one cannot
              # disturb a new connection. The kernel manual describes this the wrong way around.
              # See: https://github.com/torvalds/linux/blob/v7.3/net/ipv4/tcp_minisocks.c
              "net.ipv4.tcp_rfc1337" = 1;
              # Do not answer pings sent to the whole network, which can be used to flood someone
              # else. Already the default.
              # See: https://docs.kernel.org/networking/ip-sysctl.html
              "net.ipv4.icmp_echo_ignore_broadcasts" = 1;
              # Do not log invalid ICMP errors, so they cannot fill the log. Already the default.
              # See: https://docs.kernel.org/networking/ip-sysctl.html
              "net.ipv4.icmp_ignore_bogus_error_responses" = 1;
            };

            # Stops editing the kernel command line from the boot menu.
            loader.systemd-boot.editor = false;
          };
        };
      };
    }
    {
      nixos = {
        targets = ["gayming"];
        module = {
          lib,
          pkgs,
          ...
        }: {
          boot.extraModprobeConfig = lib.concatStrings (
            # Mac OS Extended disks. Remove this to read one on gayming. The laptop can read them.
            # Blocked because nothing on gayming uses it, for the same reason as cramfs above.
            # See: https://docs.kernel.org/filesystems/hfsplus.html
            blockModules pkgs ["hfsplus"]
            # Virtual machines cannot run virtual machines of their own.
            # Off because nothing here needs it, and a bug in it let a virtual machine get
            # around the host's protections (CVE-2021-29657).
            # See: https://docs.kernel.org/virt/kvm/x86/running-nested-guests.html
            ++ ["options kvm_amd nested=0\n"]
          );

          # Blocks hibernation as well as kexec. gayming only suspends. The laptop leaves
          # hibernation alone, although it has no swap to hibernate to.
          # See: https://github.com/NixOS/nixpkgs/blob/nixos-unstable/nixos/modules/security/misc.nix
          security.protectKernelImage = true;
        };
      };
    }
    {
      nixos = {
        targets = ["rwslaptop"];
        # Virtual machines cannot run virtual machines of their own.
        # Off because nothing here needs it, and a bug in it could let a virtual machine attack
        # the host (CVE-2019-7221).
        # See: https://docs.kernel.org/virt/kvm/x86/running-nested-guests.html
        module.boot.extraModprobeConfig = "options kvm_intel nested=0\n";
      };
    }
  ];
}
