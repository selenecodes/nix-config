{host ? "gayming"}: let
  inherit ((builtins.getFlake (toString ../.)).inputs) nixpkgs disko impermanence;
  pkgs = nixpkgs.legacyPackages.x86_64-linux;
  gaming = host == "gayming";
  layout =
    (nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        disko.nixosModules.disko
        ({lib, ...}: {
          disko.devices.disk.main.content.partitions.luks.content.passwordFile = lib.mkForce "/run/${host}-reset/luks";
        })
        (import ../lib/encrypted-disk.nix {
          inherit host;
          rollback = gaming;
          disk = "/dev/vdb";
        })
      ];
    }).config;
in
  pkgs.testers.runNixOSTest {
    name = "${host}-reset";
    nodes.machine = {lib, ...}: {
      virtualisation = {
        memorySize = 3072;
        cores = 4;
        emptyDiskImages = [6144];
        useBootLoader = true;
        mountHostNixStore = true;
        useEFIBoot = true;
      };
      boot.loader.systemd-boot.enable = true;
      boot.loader.timeout = 1;
      environment.systemPackages = [layout.system.build.destroyFormatMount pkgs.cryptsetup pkgs.btrfs-progs pkgs.mkpasswd];
      specialisation.encrypted.configuration = {
        imports =
          [(builtins.head (import ../modules/config/system/memory.nix {}).repository.features).nixos.module]
          ++ lib.optionals gaming [impermanence.nixosModules.impermanence ../modules/hosts/gayming/_rollback.nix ../modules/hosts/gayming/_home.nix];
        users.users.selene = {
          isNormalUser = true;
          hashedPasswordFile = "/persist/private/selene.hash";
        };
        boot.initrd.luks.devices = lib.mkVMOverride {cryptroot = {inherit (layout.boot.initrd.luks.devices.cryptroot) device allowDiscards;};};
        virtualisation.fileSystems = lib.genAttrs ["/" "/persist" "/var/log" "/var/lib" "/nix"] (name: let
          inherit (layout.fileSystems.${name}) device fsType options;
        in {
          device = lib.mkForce device;
          fsType = lib.mkForce fsType;
          inherit options;
          neededForBoot = true;
        });
      };
    };
    testScript = {nodes, ...}: let
      boot = nodes.machine.specialisation.encrypted.configuration.system.build.toplevel;
    in ''
      machine.wait_for_unit("multi-user.target")
      machine.succeed("mkdir -m700 /run/${host}-reset", "printf disposabletestkey >/run/${host}-reset/luks")
      machine.succeed("disko-destroy-format-mount --yes-wipe-all-disks")
      machine.succeed("install -d -m700 /mnt/persist/private", "printf test-login | mkpasswd -m yescrypt -s >/mnt/persist/private/selene.hash")
      machine.succeed("cryptsetup luksDump /dev/vdb2 | grep argon2id", "touch /mnt/gone /mnt/persist/kept /mnt/var/lib/kept", "umount -R /mnt")
      machine.succeed("${boot}/bin/switch-to-configuration boot", "sync")
      for attempt in range(2):
          machine.crash()
          machine.start()
          machine.wait_for_console_text("passphrase for disk|press TAB for no echo", timeout=60)
          machine.send_console("disposabletestkey\n")
          machine.wait_for_unit("multi-user.target", timeout=80)
          machine.succeed("test \"$(getent shadow selene | cut -d: -f2)\" = \"$(cat /persist/private/selene.hash)\"")
          machine.succeed("test -e /persist/kept", "test -e /var/lib/kept", "findmnt -t btrfs /", "findmnt -t tmpfs /tmp", "grep -q zram0 /proc/swaps")
          if "${host}" == "rwslaptop":
              machine.succeed("test -e /gone")
              if attempt == 0:
                  machine.succeed("su -s /bin/sh selene -c 'touch ~/loose'", "sync")
              else:
                  machine.succeed("test -e /home/selene/loose")
              continue
          machine.succeed("test ! -e /gone")
          if attempt == 0:
              machine.succeed("su -s /bin/sh selene -c 'touch ~/Downloads/kept ~/Documents/kept ~/trash'", "touch /gone /etc/nixos/kept", "btrfs subvolume create /nested", "sync")
              machine.succeed("su -s /bin/sh selene -c 'cd ~/.local/share/Steam && mkdir -p steamapps/common/game steamapps/compatdata/123/pfx userdata && touch steamapps/common/game/save.sav steamapps/compatdata/123/pfx/kept userdata/kept && sync'")
              machine.succeed("su -s /bin/sh selene -c 'touch ~/.config/zen/personal/cookies.sqlite ~/.config/google-chrome/kept ~/.config/mozilla/firefox/kept ~/.local/share/keyrings/kept && sync'")
              identity = machine.succeed("cat /etc/machine-id")
          else:
              machine.succeed("test -e /home/selene/Downloads/kept", "test -e /home/selene/Documents/kept", "test ! -e /home/selene/trash", "test ! -e /nested", "test -e /etc/nixos/kept")
              machine.succeed("cd /home/selene/.local/share/Steam && test -e steamapps/common/game/save.sav && test -e steamapps/compatdata/123/pfx/kept && test -e userdata/kept")
              machine.succeed("cd /home/selene && test -e .config/zen/personal/cookies.sqlite && test -e .config/google-chrome/kept && test -e .config/mozilla/firefox/kept && test -e .local/share/keyrings/kept")
              assert machine.succeed("cat /etc/machine-id") == identity
    '';
  }
