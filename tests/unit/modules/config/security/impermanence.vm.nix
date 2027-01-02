# Reboots a virtual machine to prove what stays and what goes.
# tests/integration/impermanence-install.vm.nix tests the installation. The guide has the commands: docs/security/impermanence.md.
{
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
    imports = [module sopsModule];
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
        memorySize = 1536;
        # Without a disk image, the root is a tmpfs.
        diskImage = null;
        emptyDiskImages = [512 512 512];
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

    machine.start(allow_reboot=True)
    machine.wait_for_unit("multi-user.target")
    machine.wait_for_unit("sshd.service")

    # This test tests the check before a switch without a password file to ensure nobody activates a
    # configuration that nobody can log in to.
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

    # This test tests the report with files in kept and in other places to ensure it warns about every
    # file that a reboot removes and about nothing else.
    with subtest("the report names exactly what will be lost"):
        report = machine.succeed("bash /etc/test/report --root / --kept /etc/test/kept")
        print(report)
        for path in lost:
            assert f"\t{path}\n" in report, path
        for path in kept + ["not-lost"]:
            assert path not in report, path

    before = machine.succeed(identity)
    assert "755 root\n1777 root\n700 root" in before, before
    machine.reboot()
    machine.wait_for_unit("multi-user.target")
    machine.wait_for_unit("sshd.service")

    # This test tests kept files and the identity of the machine after a reboot to ensure services,
    # users and SSH clients see the same computer.
    with subtest("listed state stays"):
        for path in kept:
            assert machine.succeed(f"cat {path}") == "data\n", path
        assert machine.succeed(identity) == before

    # This test tests files outside the kept paths after a reboot to ensure the root really starts
    # empty.
    with subtest("everything else is gone"):
        for path in lost:
            machine.fail(f"test -e {path}")

    # This test tests logins with the right and a wrong password after a reboot to ensure the password
    # file on the persistent storage is used.
    with subtest("the password still works"):
        ssh = "ssh -o StrictHostKeyChecking=no -o PubkeyAuthentication=no alice@localhost whoami"
        assert machine.succeed(f"sshpass -p correct-password {ssh}").strip() == "alice"
        machine.fail(f"sshpass -p wrong-password {ssh}")

    # This test tests a decrypted secret after a reboot to ensure the home directory with the key is
    # available before sops needs it.
    with subtest("sops finds its key"):
        assert machine.succeed("sudo -u alice cat /run/secrets/test_key") == "test_value"

    # This test tests the check before a switch when a kept path is not on the persistent storage yet
    # to ensure existing state does not seem to be lost after the switch.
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
