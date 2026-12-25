# Reboots a virtual machine to prove what stays and what goes, and formats an empty virtual disk
# with the layout for new installations. The guide has the command: docs/security/impermanence.md.
{
  disko,
  lib,
  module,
  # sops-nix, with the public test key and secrets from its own repository.
  sopsModule,
  sopsTestAssets,
  testers,
  writeText,
}: let
  # The disko package contains the same Nix code as its flake, so no extra flake input is needed.
  diskoLib = import disko.src {inherit lib;};
  newDisk = "/dev/vdd";
  layout =
    lib.recursiveUpdate (import ../lib/disks/ephemeral-root.nix {device = newDisk;})
    # Nobody can type a passphrase here.
    {disko.devices.disk.main.content.partitions.root.content.passwordFile = "${writeText "test-passphrase" "test"}";};
in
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
        environment.systemPackages = [pkgs.cryptsetup pkgs.mkpasswd pkgs.sshpass];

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
          emptyDiskImages = [512 512 512 4096];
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
          "test/report".source = ../scripts/impermanence-report.sh;
          "test/format".source = diskoLib._cliDestroyFormatMount layout pkgs;
        };
      };
    };

    testScript = ''
      check = "/etc/test/check /run/current-system test 2>&1"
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

      with subtest("the report names exactly what will be lost"):
          report = machine.succeed("bash /etc/test/report --root / --kept /etc/test/kept")
          print(report)
          for path in lost:
              assert f"\t{path}\n" in report, path
          for path in kept:
              assert path not in report, path

      before = machine.succeed(identity)
      assert "755 root\n1777 root\n700 root" in before, before
      machine.reboot()
      machine.wait_for_unit("multi-user.target")
      machine.wait_for_unit("sshd.service")

      with subtest("listed state stays"):
          for path in kept:
              assert machine.succeed(f"cat {path}") == "data\n", path
          assert machine.succeed(identity) == before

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

      with subtest("the layout for new installations formats an empty disk"):
          machine.succeed("/etc/test/format/bin/* --yes-wipe-all-disks >&2", timeout=900)
          machine.succeed("cryptsetup isLuks --type luks2 ${newDisk}2")
          mounts = {"/mnt": "tmpfs", "/mnt/boot": "vfat", "/mnt/home": "btrfs", "/mnt/nix": "btrfs", "/mnt/persist": "btrfs"}
          for path, kind in mounts.items():
              assert machine.succeed(f"findmnt -nro FSTYPE {path}").strip() == kind, path
          assert machine.succeed("stat -c %a /mnt").strip() == "755"
          assert "subvol=/@persist" in machine.succeed("findmnt -nro OPTIONS /mnt/persist")
    '';
  }
