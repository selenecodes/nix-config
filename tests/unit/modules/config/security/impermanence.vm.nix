# Reboots a virtual machine to prove what stays and what goes.
# tests/integration/impermanence-install.vm.nix tests the installation. The guide has the commands: docs/security/impermanence.md.
{
  apparmorModule,
  module,
  # sops-nix, with the public test key and secrets from its own repository.
  sopsModule,
  sopsTestAssets,
  testers,
}:
testers.runNixOSTest {
  name = "security-impermanence";

  nodes.machine = {
    config,
    lib,
    pkgs,
    ...
  }: {
    imports = [module apparmorModule sopsModule];
    options.myConfig.user.name = lib.mkOption {type = lib.types.str;};

    config = {
      myConfig = {
        user.name = "alice";
        security.impermanence.enable = true;
      };
      users.users.alice.isNormalUser = true;
      services.openssh.enable = true;

      # The same key path as on the hosts, and also read during activation.
      sops = {
        age = {
          keyFile = "/home/alice/.config/sops/age/keys.txt";
          sshKeyPaths = [];
        };
        defaultSopsFile = "${sopsTestAssets}/secrets.yaml";
        secrets.test_key.owner = "alice";
      };
      environment.systemPackages = [pkgs.mkpasswd pkgs.sshpass];

      # Stands for any service with state, such as Basalt.
      systemd.services.example = {
        wantedBy = ["multi-user.target"];
        serviceConfig = {
          Type = "oneshot";
          StateDirectory = "example";
          ExecStart = "${pkgs.coreutils}/bin/true";
        };
      };

      virtualisation = {
        # Compiles about 1,600 AppArmor profiles at the first boot, which then take 300 MB on /persist.
        cores = 4;
        memorySize = 3072;
        # Without a disk image, the root is a tmpfs.
        diskImage = null;
        emptyDiskImages = [512 1024 512];
        fileSystems = lib.genAttrs ["/nix" "/persist" "/home"] (path: {
          device =
            {
              "/nix" = "/dev/vda";
              "/persist" = "/dev/vdb";
              "/home" = "/dev/vdc";
            }.${
              path
            };
          fsType = "ext4";
          autoFormat = true;
          neededForBoot = true;
        });
      };

      environment.etc = {
        "test/check".source = config.system.preSwitchChecksScript;
        "test/kept".text = lib.concatLines config.myConfig.security.impermanence.keptPaths;
        "test/report".source = ../../../../../scripts/impermanence-report.sh;
      };
    };
  };

  testScript = ''
    # Without PATH, because nh starts the check without the usual programs.
    check = "env -i /etc/test/check /run/current-system test 2>&1"
    kept = [
        "/home/alice/file",
        "/persist/file",
        "/var/lib/example/file",
        "/var/log/file",
        "/var/tmp/file",
    ]
    lost = ["/etc/file", "/root/file", "/var/lib/forgotten/file"]
    identity = "cat /etc/machine-id /etc/ssh/ssh_host_*_key.pub /var/lib/nixos/uid-map; id alice; stat -c '%a %U' / /var/tmp /var/lib/private"

    # A profile that is compiled again is a new file, with a new change time.
    compiled_profiles = "find /var/cache/apparmor-d -type f -printf '%P %C@\\n' | sort"

    machine.start(allow_reboot=True)
    # Compiling the profiles can take longer than the 5 minutes that the other commands wait for a shell.
    machine.wait_for_console_text("Reached target Multi-User System", timeout=7200)
    machine.wait_for_unit("multi-user.target")
    machine.wait_for_unit("sshd.service")

    with subtest("a switch without a password file is refused"):
        status, output = machine.execute(check)
        assert status != 0 and "nobody could log in" in output, output

    machine.succeed(
        "install -d -m 0700 /persist/passwords",
        "mkpasswd -m yescrypt correct-password > /persist/passwords/alice",
        "install -D -m 0600 -o alice ${sopsTestAssets}/age-keys.txt /home/alice/.config/sops/age/keys.txt",
    )
    machine.succeed(check)

    for path in kept + lost:
        machine.succeed(f"mkdir -p $(dirname {path})", f"echo data > {path}")

    machine.succeed(
        "mkdir -p '/var/other disk' /var/bound /home/alice/elsewhere",
        "mount -t tmpfs none '/var/other disk'",
        "mount --bind /home/alice/elsewhere /var/bound",
        "echo data > '/var/other disk/not-lost'",
        "echo data > /var/bound/not-lost",
    )

    with subtest("the report names exactly what will be lost"):
        report = machine.succeed("bash /etc/test/report --root / --kept /etc/test/kept")
        print(report)
        for path in lost:
            assert f"\t{path}\n" in report, path
        for path in kept + ["not-lost"]:
            assert path not in report, path

    before = machine.succeed(identity)
    assert "755 root\n1777 root\n700 root" in before, before
    machine.wait_for_unit("apparmor.service")
    profiles_before = machine.succeed(compiled_profiles)
    assert profiles_before, "no AppArmor profile was compiled"
    machine.reboot()
    machine.wait_for_unit("multi-user.target")
    machine.wait_for_unit("sshd.service")

    with subtest("listed state stays"):
        for path in kept:
            assert machine.succeed(f"cat {path}") == "data\n", path
        assert machine.succeed(identity) == before

    # This test tests the compiled AppArmor profiles after a reboot to ensure the next boot does not
    # spend minutes on compiling them again.
    with subtest("AppArmor profiles are not compiled again"):
        machine.wait_for_unit("apparmor.service")
        assert machine.succeed(compiled_profiles) == profiles_before

    with subtest("everything else is gone"):
        for path in lost:
            machine.fail(f"test -e {path}")

    with subtest("the password still works"):
        ssh = "ssh -o StrictHostKeyChecking=no -o PubkeyAuthentication=no alice@localhost whoami"
        assert machine.succeed(f"sshpass -p correct-password {ssh}").strip() == "alice"
        machine.fail(f"sshpass -p wrong-password {ssh}")

    with subtest("sops finds its key"):
        assert machine.succeed("sudo -u alice cat /run/secrets/test_key") == "test_value"

    with subtest("a switch that would hide existing state is refused"):
        machine.succeed(
            "umount /var/lib/example",
            "rm -r /persist/var/lib/example",
            "echo data > /var/lib/example/file",
        )
        status, output = machine.execute(check)
        assert status != 0 and "/var/lib/example is not in /persist yet" in output, output
  '';
}
