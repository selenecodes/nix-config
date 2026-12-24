# A development virtual machine for repositories you do not trust. Off by default.
# AI agents have their own sandbox and do not use this one.
#
# How to turn it on, what it protects against and what it does not: docs/security/vm-isolation.md
{inputs, ...}: let
  # Names the virtual machine, its network interface on the host and its SSH alias.
  name = "dev-vm";
  # A two-address network between the host and the virtual machine.
  hostAddress = "10.231.7.1";
  guestAddress = "10.231.7.2";
  prefixLength = 30;
  # The only account in the virtual machine that can log in.
  guestUser = {
    name = "dev";
    uid = 1000;
  };

  # Everything that is not the public internet: the home network, the tailnet, Docker networks,
  # this host and multicast.
  # See: https://www.iana.org/assignments/iana-ipv4-special-registry/iana-ipv4-special-registry.xhtml
  privateNetworks = [
    "0.0.0.0/8"
    "10.0.0.0/8"
    "100.64.0.0/10"
    "127.0.0.0/8"
    "169.254.0.0/16"
    "172.16.0.0/12"
    "192.0.0.0/24"
    "192.168.0.0/16"
    "198.18.0.0/15"
    "224.0.0.0/3"
  ];

  guestModule = {
    authorizedKeys,
    nameservers,
  }: {
    lib,
    pkgs,
    ...
  }: {
    microvm = {
      # ====================================
      # Virtual hardware
      # ====================================
      # A small hypervisor with few emulated devices, so there is less code to attack than in QEMU.
      # See: https://github.com/cloud-hypervisor/cloud-hypervisor
      hypervisor = lib.mkDefault "cloud-hypervisor";
      # Processor cores and MiB of memory. Memory is only taken once the guest uses it.
      # See: https://microvm-nix.github.io/microvm.nix/options.html
      vcpu = lib.mkDefault 4;
      mem = lib.mkDefault 8192;
      # The network interface. The host's firewall decides what it can reach.
      # See: https://microvm-nix.github.io/microvm.nix/interfaces.html
      interfaces = [
        {
          type = "tap";
          id = name;
          mac = "02:00:00:00:00:01";
        }
      ];

      # ====================================
      # Storage
      # ====================================
      # The root filesystem is in memory, so everything outside these disks is gone after a restart.
      volumes = [
        # Home folder of the guest. The only thing that survives a restart.
        {
          image = "home.img";
          mountPoint = "/home";
          size = lib.mkDefault 32768;
        }
        # Packages that Nix downloads or builds in the guest.
        {
          image = "nix-scratch.img";
          mountPoint = "/nix/.rw-store";
          size = lib.mkDefault 32768;
        }
      ];
      # Start with an empty package disk, because Nix forgets what is on it at every restart.
      preStart = "rm -f nix-scratch.img";
      # Lets Nix in the guest add packages without changing the host's store.
      # See: https://microvm-nix.github.io/microvm.nix/shares.html
      writableStoreOverlay = "/nix/.rw-store";
      # The host's packages, read-only. Saves building a disk image on every change.
      # See: https://microvm-nix.github.io/microvm.nix/shares.html
      shares = [
        {
          proto = "virtiofs";
          tag = "ro-store";
          source = "/nix/store";
          mountPoint = "/nix/.ro-store";
          readOnly = true;
        }
      ];
    };

    fileSystems."/home" = {
      # The user's home folder is created early in the boot, so the disk has to be there by then.
      neededForBoot = true;
      # Ignore device files and programs that switch to another user.
      # See: https://man7.org/linux/man-pages/man8/mount.8.html
      options = ["nodev" "nosuid"];
    };

    # ====================================
    # Kernel
    # ====================================
    # This is the default NixOS kernel. It comes from the binary cache with its security updates.
    # A smaller kernel of our own would need a long local build for every update.

    security = {
      # Stop loading kernel modules once the guest has booted, even for root in the guest.
      # See: https://docs.kernel.org/admin-guide/sysctl/kernel.html#modules-disabled
      lockKernelModules = true;
      # Do not let root in the guest replace the running kernel.
      # See: https://docs.kernel.org/admin-guide/sysctl/kernel.html#kexec-load-disabled
      protectKernelImage = true;
      # Nobody may become root, so there is no reason to have a program for it.
      # See: https://www.sudo.ws/docs/man/sudo.man/
      sudo.enable = false;
    };
    boot.kernelParams = [
      # Clear memory when it is handed out, so old data does not leak.
      # See: https://docs.kernel.org/admin-guide/kernel-parameters.html
      "init_on_alloc=1"
      # Keep kernel caches separate, so an overflow in one reaches fewer others.
      # See: https://docs.kernel.org/admin-guide/kernel-parameters.html
      "slab_nomerge"
    ];
    boot.kernel.sysctl = {
      # A program can only debug the programs it started.
      # See: https://docs.kernel.org/admin-guide/LSM/Yama.html
      "kernel.yama.ptrace_scope" = 1;
      # Only root can read the kernel log.
      # See: https://docs.kernel.org/admin-guide/sysctl/kernel.html#dmesg-restrict
      "kernel.dmesg_restrict" = 1;
      # Hide kernel memory addresses from everyone, including root.
      # See: https://docs.kernel.org/admin-guide/sysctl/kernel.html#kptr-restrict
      "kernel.kptr_restrict" = 2;
      # Only root can use io_uring, which has had many kernel bugs.
      # See: https://docs.kernel.org/admin-guide/sysctl/kernel.html#io-uring-disabled
      "kernel.io_uring_disabled" = 1;
      # Only privileged programs can load BPF.
      # See: https://docs.kernel.org/admin-guide/sysctl/kernel.html#unprivileged-bpf-disabled
      "kernel.unprivileged_bpf_disabled" = 1;
      # Harden compiled BPF code for all users.
      # See: https://docs.kernel.org/admin-guide/sysctl/net.html#bpf-jit-harden
      "net.core.bpf_jit_harden" = 2;
    };

    # ====================================
    # Access
    # ====================================
    users = {
      # Accounts come only from this file. Nobody has a password.
      # See: https://nixos.org/manual/nixos/stable/#sec-user-management
      mutableUsers = false;
      # Confirms that no account with administrator rights can log in. Change the guest from the
      # host's configuration instead.
      allowNoPasswordLogin = true;
      users.${guestUser.name} = {
        isNormalUser = true;
        inherit (guestUser) uid;
        openssh.authorizedKeys.keys = authorizedKeys;
      };
    };
    services.openssh = {
      enable = true;
      # Keep the host key on the home disk. Otherwise SSH warns about a new key at every restart.
      hostKeys = [
        {
          type = "ed25519";
          path = "/home/.ssh-host-keys/ssh_host_ed25519_key";
        }
      ];
      settings = {
        # Only the keys from authorizedKeys get in.
        # See: https://man.openbsd.org/sshd_config
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "no";
        AllowUsers = [guestUser.name];
        # Refuse the host's SSH agent, so code in the guest can never use its keys.
        # See: https://man.openbsd.org/sshd_config#AllowAgentForwarding
        AllowAgentForwarding = false;
      };
    };

    # ====================================
    # Network
    # ====================================
    networking = {
      # IPv4 only. The host does not route IPv6 for the guest.
      enableIPv6 = false;
      # Public name servers, because the guest cannot reach the ones on the home network.
      inherit nameservers;
    };
    systemd.network.networks."10-host" = {
      matchConfig.MACAddress = "02:00:00:00:00:01";
      address = ["${guestAddress}/${toString prefixLength}"];
      gateway = [hostAddress];
    };

    # ====================================
    # Tools
    # ====================================
    environment.systemPackages = [pkgs.git];
    nix.settings = {
      # Lets a project bring its own tools with `nix develop`.
      # See: https://nix.dev/manual/nix/latest/development/experimental-features
      experimental-features = ["nix-command" "flakes"];
      # Build on the package disk instead of in memory.
      # See: https://nix.dev/manual/nix/latest/command-ref/conf-file.html#conf-build-dir
      build-dir = "/nix/.rw-store/builds";
    };
    systemd.tmpfiles.settings.isolated-vm."/nix/.rw-store/builds".d.mode = "0755";

    system.stateVersion = "26.05";
  };
in {
  repository.features = [
    {
      nixos = {
        targets = ["gayming"];
        module = {
          config,
          lib,
          pkgs,
          ...
        }: let
          cfg = config.myConfig.security.isolatedVm;
          user = config.users.users.${config.myConfig.user.name};
          id = lib.getExe' pkgs.coreutils "id";
          ip = lib.getExe' pkgs.iproute2 "ip";
        in {
          imports = [inputs.microvm.nixosModules.host];

          options.myConfig.security.isolatedVm = {
            enable = lib.mkEnableOption "the virtual machine for untrusted code";
            projectDirectory = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              example = "/home/selene/untrusted";
              description = "The one host folder that the virtual machine can read and change. Create it first.";
            };
            authorizedKeys = lib.mkOption {
              type = lib.types.listOf lib.types.singleLineStr;
              default = [];
              description = "Public SSH keys that can log in to the virtual machine.";
            };
          };

          config = lib.mkMerge [
            # The module that is imported above is on by default.
            {microvm.host.enable = cfg.enable;}

            (lib.mkIf cfg.enable {
              assertions = [
                {
                  # Only a visible folder below the home folder. This keeps out the home folder itself,
                  # .ssh, .config and system folders.
                  assertion =
                    cfg.projectDirectory
                    != null
                    && lib.hasPrefix "${user.home}/" cfg.projectDirectory
                    && builtins.match "(/[A-Za-z0-9_-][A-Za-z0-9._-]*)+" (lib.removePrefix user.home cfg.projectDirectory) != null;
                  message = "myConfig.security.isolatedVm.projectDirectory must be a folder inside ${user.home}, without spaces or hidden folders in its path.";
                }
                {
                  assertion = cfg.authorizedKeys != [];
                  message = "myConfig.security.isolatedVm.authorizedKeys needs at least one public SSH key.";
                }
                {
                  assertion = config.networking.nftables.enable && config.networking.firewall.enable;
                  message = "myConfig.security.isolatedVm needs networking.nftables and networking.firewall to keep the virtual machine away from other devices.";
                }
              ];

              # ====================================
              # Virtual machine
              # ====================================
              microvm = {
                # The command creates virtual machines outside this configuration.
                # See: https://microvm-nix.github.io/microvm.nix/microvm-command.html
                host.installCommand = false;
                vms.${name} = {
                  # Start it by hand, so it takes no memory when it is not used.
                  # See: https://microvm-nix.github.io/microvm.nix/declarative.html
                  autostart = lib.mkDefault false;
                  config = {
                    imports = [
                      (guestModule {
                        inherit (cfg) authorizedKeys;
                        nameservers = builtins.filter (server: !(lib.hasInfix ":" server)) config.networking.nameservers;
                      })
                    ];
                    # The one shared folder.
                    microvm.shares = lib.optional (cfg.projectDirectory != null) {
                      proto = "virtiofs";
                      tag = "project";
                      source = cfg.projectDirectory;
                      mountPoint = "/home/${guestUser.name}/project";
                      # Cannot be combined with the user translation below.
                      posixAcl = false;
                      extraArgs = [
                        # Everything the guest creates belongs to the host user, never to root. The
                        # host user's files belong to the guest user.
                        # See: https://gitlab.com/virtio-fs/virtiofsd/-/blob/main/README.md
                        ''--translate-uid "squash-guest:0:$(${id} -u ${user.name}):4294967295"''
                        ''--translate-uid "host:$(${id} -u ${user.name}):${toString guestUser.uid}:1"''
                        ''--translate-gid "squash-guest:0:$(${id} -g ${user.name}):4294967295"''
                        ''--translate-gid "host:$(${id} -g ${user.name}):100:1"''
                        # Do not create device files or programs with extra rights on the host.
                        # See: https://man7.org/linux/man-pages/man7/capabilities.7.html
                        "--modcaps=-mknod:-setfcap"
                      ];
                    };
                    fileSystems."/home/${guestUser.name}/project".options = ["nodev" "nosuid"];
                  };
                };
              };
              # If the folder does not exist yet, give it to the user instead of to the hypervisor.
              systemd.tmpfiles.settings."10-microvm" = lib.mkIf (cfg.projectDirectory != null) {
                ${cfg.projectDirectory}.d = lib.mkForce {
                  user = ":${user.name}";
                  group = ":${user.group}";
                  mode = ":0755";
                };
              };

              # Parts of the imported module that this virtual machine does not need.
              # Sharing equal memory pages between programs can leak what is in them.
              # See: https://docs.kernel.org/admin-guide/mm/ksm.html
              hardware.ksm.enable = false;
              # A privileged helper that connects QEMU to network bridges.
              # See: https://wiki.qemu.org/Features/HelperNetworking
              security.wrappers.qemu-bridge-helper.enable = false;
              environment.etc."qemu/bridge.conf".enable = false;

              systemd.services = {
                "microvm@${name}".serviceConfig = {
                  # If code breaks out of the virtual machine, it is still stuck in this service.
                  # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html
                  CapabilityBoundingSet = "";
                  NoNewPrivileges = true;
                  PrivateTmp = true;
                  ProtectControlGroups = true;
                  ProtectHome = true;
                  ProtectKernelModules = true;
                  ProtectKernelTunables = true;
                  ProtectSystem = "strict";
                  ReadWritePaths = ["${config.microvm.stateDir}/${name}"];
                  RestrictSUIDSGID = true;
                  # The hypervisor passes network packets to the interface and needs no connections of its own.
                  # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.resource-control.html
                  IPAddressDeny = "any";
                  # Only the devices for virtual machines and network interfaces.
                  # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.resource-control.html
                  DevicePolicy = "closed";
                  DeviceAllow = ["/dev/kvm rw" "/dev/net/tun rw"];
                };

                "microvm-tap-interfaces@${name}" = {
                  # No firewall means no virtual machine.
                  requires = ["nftables.service"];
                  after = ["nftables.service"];
                  serviceConfig.ExecStartPost = [
                    # Nothing on this interface uses IPv6.
                    # See: https://docs.kernel.org/networking/ip-sysctl.html
                    "${lib.getExe' pkgs.procps "sysctl"} -w net.ipv6.conf.${name}.disable_ipv6=1"
                    "${ip} address add ${hostAddress}/${toString prefixLength} dev ${name}"
                  ];
                };
              };

              # ====================================
              # Network
              # ====================================
              # The interface gets its address from the service above.
              # See: https://networkmanager.dev/docs/api/latest/NetworkManager.conf.html
              networking.networkmanager.unmanaged = ["interface-name:${name}"];
              # Route the guest's traffic to the internet. The Docker module already turns this on.
              # See: https://docs.kernel.org/networking/ip-sysctl.html
              boot.kernel.sysctl."net.ipv4.conf.all.forwarding" = lib.mkOverride 99 true;

              # A table of our own, next to the ones from the NixOS firewall and Docker. A packet has to
              # pass all of them, so an accept here opens nothing and a drop here is final.
              # See: https://wiki.nftables.org/wiki-nftables/index.php/Configuring_chains
              networking.nftables.tables.isolated-vm = {
                family = "inet";
                content = ''
                  # From the virtual machine to this host.
                  chain input {
                    type filter hook input priority filter - 10; policy accept;
                    iifname != "${name}" accept
                    # Answers to connections that the host made, such as SSH.
                    ct state established,related accept
                    drop
                  }

                  # From and to everything else.
                  chain forward {
                    type filter hook forward priority filter - 10; policy accept;
                    # Nobody but the host may connect to the virtual machine.
                    oifname "${name}" ct state established,related accept
                    oifname "${name}" drop
                    iifname != "${name}" accept
                    # The virtual machine may only reach the public internet, and not through Tailscale.
                    ip saddr != ${guestAddress} drop
                    meta nfproto ipv6 drop
                    oifname "${config.services.tailscale.interfaceName}" drop
                    ip daddr { ${lib.concatStringsSep ", " privateNetworks} } drop
                  }

                  # Send the guest's traffic out with the host's own address.
                  chain postrouting {
                    type nat hook postrouting priority srcnat; policy accept;
                    ip saddr ${guestAddress} oifname != "${name}" masquerade
                  }
                '';
              };

              # `ssh dev-vm` logs in to the virtual machine.
              # See: https://man.openbsd.org/ssh_config
              programs.ssh.extraConfig = ''
                Host ${name}
                  HostName ${guestAddress}
                  User ${guestUser.name}
                  ForwardAgent no
                  ForwardX11 no
              '';
            })
          ];
        };
      };
    }
  ];
}
