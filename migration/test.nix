let
  pkgs = (builtins.getFlake (toString ../.)).nixosConfigurations.gayming.pkgs;
in
  pkgs.testers.runNixOSTest {
    name = "gayming-migration";
    nodes = {
      unraid = {
        virtualisation = {
          docker.enable = true;
          diskSize = 3072;
          memorySize = 1536;
        };
        environment.systemPackages = [pkgs.docker-compose];
        services.dnsmasq = {
          enable = true;
          settings = {
            interface = "eth1";
            port = 0;
            dhcp-range = "192.168.1.100,192.168.1.120,255.255.255.0,1h";
          };
        };
        networking.firewall.allowedUDPPorts = [67];
        networking.firewall.allowedTCPPorts = [7654];
      };
      client = {
        virtualisation = {
          memorySize = 3072;
          cores = 4;
          emptyDiskImages = [768];
          useBootLoader = true;
          mountHostNixStore = true;
          useEFIBoot = true;
        };
        boot.loader.systemd-boot.enable = true;
        environment.systemPackages = [pkgs.cryptsetup pkgs.clevis pkgs.e2fsprogs];
        specialisation.encrypted.configuration = {
          imports = [
            (import ./unlock.nix {
              device = "/dev/vdb";
              driver = "virtio_net";
              vm = true;
              interface = "eth1";
            })
          ];
          virtualisation.rootDevice = "/dev/mapper/cryptroot";
        };
      };
    };
    testScript = {nodes, ...}: let
      boot = nodes.client.specialisation.encrypted.configuration.system.build.toplevel;
    in ''
      start_all()
      client.wait_for_unit("multi-user.target")
      url = "http://${nodes.unraid.networking.primaryIPAddress}:7654"
      unraid.wait_for_unit("docker.service")
      unraid.succeed("install -d -m700 -o7654 -g7654 /keys", "docker load -i ${import ./tang-image.nix}")
      compose = "TANG_LAN_IP=${nodes.unraid.networking.primaryIPAddress} TANG_KEYS=/keys docker-compose -p tang -f ${./compose.yaml}"
      unraid.succeed(f"{compose} up -d")
      client.wait_until_succeeds(f"curl -fsS {url}/adv", timeout=30)
      thp = unraid.succeed(f"{compose} exec -T tang tang-show-keys 7654").strip()
      assert len(thp) == 43
      unraid.succeed(f"{compose} restart")
      client.wait_until_succeeds(f"curl -fsS {url}/adv", timeout=30)
      client.succeed(
          "mkfs.ext4 -F -b 4096 -U 613bdf8d-9f16-4368-a61f-7042c9f9daf6 /dev/vdb",
          "udevadm trigger /dev/vdb", "udevadm settle", "mkdir -p /mnt/test",
          "mount /dev/vdb /mnt/test", "echo preserved >/mnt/test/proof",
      )
      client.succeed("dd if=/dev/urandom of=/mnt/test/blob bs=1M count=8")
      digest = client.succeed("sha256sum /mnt/test/blob").split()[0]
      client.fail("bash ${./convert.sh}")
      client.succeed("umount /mnt/test", "bash ${./convert.sh}")
      client.succeed("printf '%s\\n' 'BACKED-UP /dev/vdb' testpassword1234 testpassword1234 | bash ${./convert.sh} --convert")
      client.fail("bash ${./convert.sh} --convert")
      client.succeed(f"""echo testpassword1234 | clevis luks bind -y -k - -d /dev/vdb tang '{{"url":"{url}","thp":"{thp}"}}'""")
      client.succeed("${boot}/bin/switch-to-configuration boot", "sync")
      client.crash()
      client.start()
      client.wait_for_unit("multi-user.target", timeout=100)
      client.succeed("grep -x preserved /proof", "mount | grep '/dev/mapper/cryptroot on / '")
      assert client.succeed("sha256sum /blob").split()[0] == digest
      unraid.succeed(f"{compose} stop")
      client.fail(f"curl -fsS --max-time 5 {url}/adv")
      client.succeed("sync")
      client.crash()
      client.start()
      client.wait_for_console_text("passphrase for disk|press TAB for no echo", timeout=90)
      client.send_console("testpassword1234\n")
      client.wait_for_unit("multi-user.target", timeout=90)
      client.succeed("grep -x preserved /proof", "mount | grep '/dev/mapper/cryptroot on / '")
      assert client.succeed("sha256sum /blob").split()[0] == digest

      unraid.succeed(f"{compose} start")
      client.wait_until_succeeds(f"curl -fsS {url}/adv", timeout=30)
      client.succeed("sync")
      client.crash()
      client.start()
      client.block()
      client.wait_for_console_text("passphrase for disk|press TAB for no echo", timeout=90)
      client.send_console("testpassword1234\n")
      client.wait_for_unit("multi-user.target", timeout=120)
      assert client.succeed("sha256sum /blob").split()[0] == digest
    '';
  }
