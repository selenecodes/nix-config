# The kernel settings that are active after booting the host's own kernel.
{
  lib,
  hostConfig,
  host,
  ...
}: let
  username = hostConfig.myConfig.user.name;
  # nix-mineral writes one `install <module> <program that refuses>` line for each blocked module.
  blockedModules = lib.concatMap (line: let
    match = builtins.match "install ([^ ]+) .*" line;
  in
    lib.optionals (match != null) match) (lib.splitString "\n" hostConfig.environment.etc."modprobe.d/nix-mineral_disable-kmodules.conf".text);
in {
  nodes.machine = {pkgs, ...}: {
    imports = [host];
    environment.systemPackages = [pkgs.python3];
    # Tries one thing and prints "ok" or the name of the error.
    environment.etc."probe.py".text = ''
      import ctypes, errno, socket, struct, sys

      libc = ctypes.CDLL(None, use_errno=True)

      def syscall(number, *arguments):
          if libc.syscall(number, *arguments) < 0:
              raise OSError(ctypes.get_errno(), "syscall failed")

      def bpf():
          # The smallest valid program: r0 = 0; exit.
          program = ctypes.create_string_buffer(struct.pack("<BBhiBBhi", 0xB7, 0, 0, 0, 0x95, 0, 0, 0))
          license = ctypes.create_string_buffer(b"GPL")
          # BPF_PROG_LOAD of a BPF_PROG_TYPE_SOCKET_FILTER.
          attributes = struct.pack("<IIQQ", 1, 2, ctypes.addressof(program), ctypes.addressof(license))
          syscall(321, 5, ctypes.create_string_buffer(attributes, 128), 128)

      def io_uring():
          syscall(425, 1, ctypes.create_string_buffer(120))

      def af_alg(kind, name):
          with socket.socket(socket.AF_ALG, socket.SOCK_SEQPACKET) as algorithm:
              algorithm.bind((kind, name))

      probes = {
          "bpf": bpf,
          "io_uring": io_uring,
          "hash": lambda: af_alg("hash", "sha256"),
          "aead": lambda: af_alg("aead", "gcm(aes)"),
          "sctp": lambda: socket.socket(socket.AF_INET, socket.SOCK_STREAM, 132),
          "tipc": lambda: socket.socket(socket.AF_TIPC, socket.SOCK_STREAM),
          "rds": lambda: socket.socket(21, socket.SOCK_SEQPACKET),
      }
      try:
          probes[sys.argv[1]]()
          print("ok")
      except OSError as error:
          print(errno.errorcode[error.errno])
    '';
  };

  testScript = {nodes, ...}: ''
    import json

    sysctls = json.loads(${builtins.toJSON (builtins.toJSON (lib.filterAttrs (_: value: value != null) nodes.machine.boot.kernel.sysctl))})
    blocked_modules = json.loads('${builtins.toJSON blockedModules}')

    def probe(name, user="${username}"):
        return machine.succeed(f"runuser -u {user} -- python3 /etc/probe.py {name}").strip()

    machine.start()
    # Without KVM, booting takes longer than the 5 minutes that the other commands wait.
    machine.wait_for_console_text("Reached target Multi-User System")
    machine.wait_for_unit("multi-user.target")

    # This test tests the version of the running kernel to ensure the other checks are about the
    # kernel that the real host uses.
    with subtest("the host's kernel runs"):
        assert machine.succeed("uname -r").strip() == "${hostConfig.boot.kernelPackages.kernel.modDirVersion}"

    # This test tests the state of the kernel for each hardening parameter to ensure the kernel did
    # not ignore a parameter that is only present in the configuration.
    with subtest("kernel parameters have effect"):
        kernel_log = machine.succeed("dmesg")
        # init_on_alloc=1
        assert "heap alloc:on" in kernel_log
        # iommu.strict=1
        assert "strict mode (set via kernel command line)" in kernel_log
        # page_alloc.shuffle=1
        assert machine.succeed("cat /sys/module/page_alloc/parameters/shuffle").strip() == "Y"
        # slab_nomerge: merged caches would have names that start with a colon.
        machine.succeed("test -d /sys/kernel/slab/dentry")
        machine.fail("ls /sys/kernel/slab | grep '^:'")
        # vsyscall=none
        machine.fail("grep vsyscall /proc/self/maps")
        # nohibernate, from protectKernelImage
        assert machine.succeed("cat /sys/power/disk").strip() == "[disabled]"

    # This test tests the value of every configured sysctl after booting to ensure no service or
    # default replaces a hardened value at startup.
    with subtest("sysctls are active"):
        wrong = []
        for name, value in sysctls.items():
            if "*" in name:
                # A pattern for every interface. The next check looks at those.
                continue
            expected = str(int(value) if isinstance(value, bool) else value).split()
            actual = machine.succeed(f"sysctl -n {name}").split()
            # kernel.printk has four numbers and we only set the first.
            if actual[: len(expected)] != expected:
                wrong.append(f"{name} is {actual}, not {expected}")
        assert not wrong, wrong

    # This test tests the redirect settings of each interface, including one that is added later to
    # ensure another computer cannot change the route of traffic.
    with subtest("no network interface accepts or sends redirects"):
        # `all` does not always overrule the value of an interface, so look at each one,
        # including one that appears later. Redirects never arrive over loopback.
        machine.succeed("ip link add later type dummy")
        redirects = machine.succeed(
            "grep -H . /proc/sys/net/ipv4/conf/*/{accept,send}_redirects /proc/sys/net/ipv6/conf/*/accept_redirects"
        ).splitlines()
        assert any("/later/" in line for line in redirects) and any("/eth1/" in line for line in redirects), redirects
        wrong = [line for line in redirects if not line.endswith(":0") and "/lo/" not in line]
        assert not wrong, wrong

    # This test tests BPF and io_uring as root and as the normal user to ensure programs of the user
    # cannot reach these parts of the kernel, while system services can.
    with subtest("only root can load BPF and use io_uring"):
        for name in ["bpf", "io_uring"]:
            assert probe(name, "root") == "ok"
            assert probe(name) == "EPERM"

    # This test tests modules that are blocked, by loading them directly and through a program that
    # needs them to ensure the kernel would have them without the block and cannot load them with it.
    with subtest("blocked modules cannot be loaded"):
        # The upstream list also names modules that this kernel does not have or that are built in, so
        # these are the ones that must be there and must be blocked.
        important = ["algif_aead", "ksmbd", "n_gsm", "rds", "sctp", "tipc"]
        assert set(important) <= set(blocked_modules), blocked_modules
        # Without the block, this kernel would have them.
        machine.succeed(f"modinfo {' '.join(important)}")
        # A module that is built in cannot be blocked.
        built_in = machine.succeed("sed 's|.*/||; s|[.]ko$||; s|-|_|g' /run/booted-system/kernel-modules/lib/modules/*/modules.builtin").split()
        for module in important:
            assert module not in built_in, f"{module} is built into the kernel"
            machine.fail(f"modprobe {module}")
        # The kernel loads these by itself when a program asks for them.
        for name in ["sctp", "tipc", "rds", "aead"]:
            result = probe(name, "root")
            assert result in ["EPROTONOSUPPORT", "EAFNOSUPPORT", "ENOENT"], f"{name}: {result}"
        loaded = [line.split()[0] for line in machine.succeed("cat /proc/modules").splitlines()]
        # The virtual machine loads its CD drive from the initrd, so only look at the modules above.
        assert not set(loaded) & set(important), loaded

    # This test tests a kernel module that Bluetooth needs to ensure the block list does not block
    # more than intended.
    with subtest("other modules still load"):
        # Bluetooth needs this one, and its service runs as root.
        assert probe("hash", "root") == "ok"

    # This test tests a user namespace that the normal user creates to ensure browsers and containers
    # can still build their own sandbox.
    with subtest("user namespaces still work"):
        assert machine.succeed("runuser -u ${username} -- unshare --user --map-root-user id -u").strip() == "0"
  '';
}
