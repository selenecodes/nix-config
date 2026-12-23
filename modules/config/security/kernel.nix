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
            # Kernel crypto for user space. algif_hash and algif_skcipher stay
            # available: BlueZ and cryptsetup use them.
            "algif_aead"
            "algif_rng"
            # Network protocols
            "appletalk"
            "atm"
            "ax25"
            "dccp"
            "n_hdlc"
            "netrom"
            "rds"
            "rose"
            "sctp"
            "tipc"
            # Filesystems, including HFS+ disks formatted on a Mac
            "cramfs"
            "freevxfs"
            "hfs"
            "hfsplus"
            "jffs2"
            "ksmbd"
            # FireWire and the video test driver
            "firewire_core"
            "vivid"
          ];
        in {
          boot = {
            # `install` also stops modprobe from loading a module by name.
            # blacklistedKernelModules only stops loading by alias.
            extraModprobeConfig =
              lib.concatMapStrings (name: "install ${name} ${pkgs.coreutils}/bin/false\n") blockedModules
              + "options kvm_amd nested=0\n";

            kernelParams = [
              "init_on_alloc=1"
              "iommu.strict=1"
              "page_alloc.shuffle=1"
              "slab_nomerge"
              "vsyscall=none"
            ];

            kernel.sysctl = {
              "fs.protected_fifos" = 2;
              "fs.protected_regular" = 2;
              "kernel.dmesg_restrict" = 1;
              "kernel.kptr_restrict" = 2;
              # Only the secure attention key (Alt+SysRq+K).
              "kernel.sysrq" = 4;
              "kernel.unprivileged_bpf_disabled" = 1;
              "kernel.yama.ptrace_scope" = 1;
              "net.core.bpf_jit_harden" = 2;
              "net.ipv4.conf.all.accept_redirects" = 0;
              "net.ipv4.conf.all.send_redirects" = 0;
              "net.ipv4.conf.default.accept_redirects" = 0;
              "net.ipv4.conf.default.send_redirects" = 0;
              "net.ipv6.conf.all.accept_redirects" = 0;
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
