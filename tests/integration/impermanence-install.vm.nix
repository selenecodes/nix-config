# Installs a virtual machine on an empty disk like the guide does, and boots it from that disk.
# The guide has the command: docs/security/impermanence.md.
{
  disko,
  lib,
  module,
  # sops-nix, with the public test key and secrets from its own repository.
  sopsModule,
  sopsTestAssets,
  testers,
}: let
  # The disko package contains the same Nix code as its flake, so no extra flake input is needed.
  diskoLib = import disko.src {inherit lib;};
  # The real layout, without changes: disko asks for the passphrase.
  layout = import ../../lib/disks/ephemeral-root.nix {device = "/dev/vda";};

  # Both machines are the same computer: first started from an installer, then from its disk.
  computer = {
    nix.enable = true;
    virtualisation = {
      # cryptsetup only uses 2 GiB for the passphrase with at least twice that.
      memorySize = 5120;
      diskImage = "./computer.qcow2";
      diskSize = 12 * 1024;
    };
  };
in
  testers.runNixOSTest {
    name = "security-impermanence-install";

    nodes = {
      installer = {
        nodes,
        pkgs,
        ...
      }: {
        imports = [computer];
        environment = {
          systemPackages = [pkgs.cryptsetup pkgs.mkpasswd];
          etc."test/format".source = diskoLib._cliDestroyFormatMount layout pkgs;
        };
        # There is no network, so take everything from the installer.
        nix.settings.substituters = lib.mkForce [];
        system.extraDependencies = [nodes.installed.system.build.toplevel];
        virtualisation = {
          # Copying the whole system from a shared folder opens too many files.
          useNixStoreImage = true;
          # Nix only knows which packages are there if it can write to the store.
          writableStore = true;
          emptyDiskImages = [1024];
          # After the disk of the computer and the packages.
          rootDevice = "/dev/vdc";
          fileSystems."/".autoFormat = true;
        };
      };

      installed = {pkgs, ...}: {
        imports = [computer module sopsModule ../../lib/disks/ephemeral-root-mounts.nix];
        options.myConfig.user.name = lib.mkOption {type = lib.types.str;};

        config = {
          myConfig = {
            user.name = "alice";
            security.impermanence.enable = true;
          };
          users.users.alice.isNormalUser = true;
          services.openssh.enable = true;
          environment.systemPackages = [pkgs.cryptsetup pkgs.sshpass];
          boot.loader.systemd-boot.enable = true;
          # Tests leave this out, but nixos-install needs it. It also runs the password check.
          system.switch.enable = true;

          sops = {
            age = {
              keyFile = "/home/alice/.config/sops/age/keys.txt";
              sshKeyPaths = [];
            };
            defaultSopsFile = "${sopsTestAssets}/secrets.yaml";
            secrets.test_key.owner = "alice";
          };

          virtualisation = {
            useBootLoader = true;
            useEFIBoot = true;
            efi.keepVariables = false;
            # Only the filesystems from the layout.
            useDefaultFilesystems = false;
            fileSystems = lib.mkForce {};
          };
        };
      };
    };

    testScript = {nodes, ...}: ''
      passphrase = "correct horse battery"
      disk = "/dev/disk/by-partlabel/disk-main-root"
      password_file = "/mnt/persist/passwords/alice"
      install = "nixos-install --system ${nodes.installed.system.build.toplevel} --no-root-passwd --no-channel-copy < /dev/null 2>&1"
      identity = "cat /etc/machine-id /etc/ssh/ssh_host_*_key.pub"

      def unlock_and_boot():
          installed.start()
          installed.wait_for_console_text("[Pp]assphrase for", timeout=900)
          installed.send_console(passphrase + "\n")
          installed.wait_for_unit("multi-user.target", timeout=900)
          installed.wait_for_unit("sshd.service")

      def login(password):
          return f"sshpass -p {password} ssh -o StrictHostKeyChecking=no -o PubkeyAuthentication=no alice@localhost whoami"

      installer.start()
      # Both machines use the same disk and the same firmware settings.
      installed.state_dir = installer.state_dir
      installer.wait_for_unit("multi-user.target")

      # This test tests the formatting of an empty disk with the real layout to ensure the disk is
      # encrypted with strong settings and the passphrase opens it.
      with subtest("the layout formats an empty disk and asks for the passphrase"):
          installer.succeed(
              f"printf '%s\\n%s\\n%s\\n' '{passphrase}' '{passphrase}' '{passphrase}' > /tmp/answers",
              "/etc/test/format/bin/* --yes-wipe-all-disks < /tmp/answers >&2",
              timeout=1800,
          )
          header = installer.succeed(f"cryptsetup luksDump {disk}")
          print(header)
          for text in ["Version:       \t2", "aes-xts-plain64", "512 bits", "argon2id"]:
              assert text in header, text
          installer.succeed(f"printf '%s' '{passphrase}' | cryptsetup open --test-passphrase --key-file - {disk}")

      installer.succeed(
          "install -d -m 0700 /mnt/persist/passwords",
          "install -D -m 0600 ${sopsTestAssets}/age-keys.txt /mnt/home/alice/.config/sops/age/keys.txt",
          "chown -R 1000:100 /mnt/home/alice",
      )
      for name, content in {"no": None, "an empty": "", "a cut off": "$y$j9T$", "a plain text": "correct-password"}.items():
          # This test tests the installation with each password file that cannot work to ensure nobody
          # installs a computer that nobody can log in to.
          with subtest(f"the installation stops with {name} password file"):
              if content is not None:
                  installer.succeed(f"printf '%s' '{content}' > {password_file}")
              status, output = installer.execute(install, timeout=1800)
              assert status != 0 and "nobody could log in" in output, output
              installer.fail("find /mnt/boot -name '*.efi' | grep .")

      # This test tests the installation with a valid password hash to ensure the check before it does
      # not refuse a correct setup.
      with subtest("the installation works with a password hash"):
          installer.succeed(f"mkpasswd -m yescrypt first-password > {password_file}")
          installer.succeed(install, timeout=1800)
          installer.succeed("umount -R /mnt", "cryptsetup close cryptroot", "sync")
          installer.shutdown()

      # This test tests the first start from the installed disk to ensure the passphrase, mounts,
      # TRIM, scrub, login and secrets all work on the new system.
      with subtest("it starts from the disk"):
          unlock_and_boot()
          assert installed.succeed("findmnt -nro FSTYPE /").strip() == "tmpfs"
          options = installed.succeed("findmnt -nro OPTIONS /").strip().split(",")
          assert "size=8388608k" in options and "mode=755" in options and "noswap" not in options, options
          assert installed.succeed("findmnt -nro FSTYPE /boot").strip() == "vfat"
          assert installed.succeed("lsblk -bnro SIZE /dev/disk/by-partlabel/boot").strip() == str(2 * 1024**3)
          for path in ["/home", "/nix", "/persist"]:
              assert installed.succeed(f"findmnt -nro FSTYPE {path}").strip() == "btrfs", path
          assert "allow_discards" in installed.succeed("dmsetup table cryptroot")
          installed.succeed("fstrim -v /persist >&2")
          installed.succeed("systemctl is-active btrfs-scrub@persist.timer", "systemctl start btrfs-scrub@persist.service")
          installed.wait_until_succeeds("btrfs scrub status /nix | grep finished", timeout=600)
          installed.succeed("btrfs scrub status /nix | grep 'no errors found'")
          assert installed.succeed(login("first-password")).strip() == "alice"
          assert installed.succeed("sudo -u alice cat /run/secrets/test_key") == "test_value"

      before = installed.succeed(identity)
      installed.succeed("echo data > /home/alice/file", "echo data > /var/log/file", "echo data > /etc/file", "sync")
      installed.shutdown()

      # This test tests files and identities after a second start to ensure listed state is kept and a
      # file elsewhere on the root is gone.
      with subtest("a reboot keeps the listed state and nothing else"):
          unlock_and_boot()
          assert installed.succeed(identity) == before
          installed.succeed("test -e /home/alice/file", "test -e /var/log/file")
          installed.fail("test -e /etc/file")
          assert installed.succeed("sudo -u alice cat /run/secrets/test_key") == "test_value"
          installed.shutdown()

      # This test tests a new password hash that is written from the installer to ensure someone who
      # forgot the password can log in again, and the old password stops working.
      with subtest("a lost password can be replaced from the installer"):
          installer.start()
          installer.wait_for_unit("multi-user.target")
          installer.succeed(
              f"printf '%s' '{passphrase}' | cryptsetup open --key-file - {disk} cryptroot",
              "mkdir -p /mnt && mount -o subvol=@persist /dev/mapper/cryptroot /mnt",
              "mkpasswd -m yescrypt second-password > /mnt/passwords/alice",
              "umount /mnt",
              "cryptsetup close cryptroot",
              timeout=900,
          )
          installer.shutdown()
          unlock_and_boot()
          assert installed.succeed(login("second-password")).strip() == "alice"
          installed.fail(login("first-password"))
    '';
  }
