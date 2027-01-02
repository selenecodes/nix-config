# Who can log in over SSH, and from which networks.
{
  lib,
  pkgs,
  hostConfig,
  host,
  ...
}: let
  topology = import ../../../../lib/ai/topology.nix;
  username = hostConfig.myConfig.user.name;
  password = "correct-password";
  # Public test keys from Nixpkgs. They open nothing outside these tests.
  keys = import "${pkgs.path}/nixos/tests/ssh-keys.nix" pkgs;

  # Three separate networks. tailscale0 is a normal network card with the name of the
  # Tailscale interface, because the firewall only looks at the name.
  networks = {
    home = {
      vlan = 1;
      ipv4 = {
        host = topology.gayming.address;
        client = "10.10.99.99";
        prefixLength = 16;
      };
      ipv6 = {
        host = "fd00:1::1";
        client = "fd00:1::2";
        prefixLength = 64;
      };
    };
    other = {
      vlan = 2;
      ipv4 = {
        host = "192.168.77.1";
        client = "192.168.77.2";
        prefixLength = 24;
      };
      ipv6 = {
        host = "fd00:2::1";
        client = "fd00:2::2";
        prefixLength = 64;
      };
    };
    tailscale0 = {
      vlan = 3;
      ipv4 = {
        host = "100.64.0.1";
        client = "100.64.0.2";
        prefixLength = 10;
      };
      ipv6 = {
        host = "fd7a:115c:a1e0::1";
        client = "fd7a:115c:a1e0::2";
        prefixLength = 48;
      };
    };
  };
  connectTo = side: {
    virtualisation = {
      vlans = [];
      interfaces =
        lib.mapAttrs (_: network: {
          inherit (network) vlan;
          assignIP = false;
        })
        networks;
    };
    networking.interfaces =
      lib.mapAttrs (_: network:
        lib.genAttrs ["ipv4" "ipv6"] (family: {
          addresses = [
            {
              address = network.${family}.${side};
              inherit (network.${family}) prefixLength;
            }
          ];
        }))
      networks;
  };
in {
  nodes = {
    server = {
      imports = [host (connectTo "host")];

      # Everyone below has the test key, so only the SSH settings can turn them away.
      users.users = {
        ${username} = {
          inherit password;
          openssh.authorizedKeys.keys = [keys.snakeOilEd25519PublicKey];
        };
        root.openssh.authorizedKeys.keys = [keys.snakeOilEd25519PublicKey];
        someone-else = {
          isNormalUser = true;
          openssh.authorizedKeys.keys = [keys.snakeOilEd25519PublicKey];
        };
      };
      # sshd ignores a client for a while after a few failures. Those failures are the test here.
      services.openssh.settings.PerSourcePenaltyExemptList = networks.home.ipv4.client;
      environment.systemPackages = [pkgs.netcat];
    };
    client = {pkgs, ...}: {
      imports = [(connectTo "client")];
      environment.systemPackages = [pkgs.netcat pkgs.sshpass];
    };
  };

  testScript = ''
    import json

    networks = json.loads('${builtins.toJSON networks}')
    home = networks["home"]["ipv4"]["host"]

    def ssh(user, options, prefix=""):
        return client.execute(
            f"{prefix} ssh -F /dev/null -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null"
            f" -o ConnectTimeout=60 {options} {user}@{home} whoami 2>&1 </dev/null"
        )

    def assert_denied(user, options, prefix=""):
        status, output = ssh(user, options, prefix)
        # The list in brackets is what the server still accepts.
        assert status != 0 and "Permission denied (publickey)" in output, output

    start_all()
    # Without KVM, booting takes longer than the 5 minutes that the other commands wait.
    server.wait_for_console_text("Reached target Multi-User System")
    client.wait_for_console_text("Reached target Multi-User System")
    server.wait_for_unit("multi-user.target")
    server.wait_for_open_port(22)
    client.wait_for_unit("multi-user.target")
    client.succeed("install -m 600 ${keys.snakeOilEd25519PrivateKey} /root/known")
    client.succeed("ssh-keygen -q -t ed25519 -N ''' -f /root/unknown")

    known_key = "-o BatchMode=yes -o IdentitiesOnly=yes -i /root/known"

    # This test tests a login with the authorised key to ensure the checks below fail because of the
    # SSH settings and not because SSH is broken.
    with subtest("the authorised key works"):
        status, output = ssh("${username}", known_key)
        assert status == 0 and output.splitlines()[-1] == "${username}", output

    # This test tests a login with a key that is not authorised to ensure only known keys give access.
    with subtest("an unknown key is rejected"):
        assert_denied("${username}", "-o BatchMode=yes -o IdentitiesOnly=yes -i /root/unknown")

    # This test tests a login with the correct password to ensure guessing or stealing the password is
    # not enough to log in over SSH.
    with subtest("the correct password is rejected"):
        # Prove that the password itself is right, so only the SSH settings refuse it.
        server.succeed("grep -q '^${username}:[$]' /etc/shadow")
        for method in ["password", "keyboard-interactive"]:
            assert_denied(
                "${username}",
                f"-o PubkeyAuthentication=no -o PreferredAuthentications={method}",
                "sshpass -p ${password}",
            )

    # This test tests logins as root and as another user with an authorised key to ensure only the
    # listed user can log in, even if another account has a key.
    with subtest("root and users who are not on the list are rejected"):
        assert_denied("root", known_key)
        assert_denied("someone-else", known_key)

    # This test tests a connection that only offers an older key exchange to ensure recorded traffic
    # cannot be decrypted later with a quantum computer.
    with subtest("key exchange without post-quantum protection is refused"):
        status, output = ssh("${username}", f"{known_key} -o KexAlgorithms=curve25519-sha256")
        assert status != 0 and "no matching key exchange method" in output, output

    # The rule for the home network only names its IPv4 range, so SSH over IPv6 is closed there.
    # The rule for Tailscale names the interface, so it covers both.
    reachable = {
        ("home", "ipv4"): True,
        ("home", "ipv6"): False,
        ("other", "ipv4"): False,
        ("other", "ipv6"): False,
        ("tailscale0", "ipv4"): True,
        ("tailscale0", "ipv6"): True,
    }
    for (network, family), is_open in reachable.items():
        # This test tests the SSH port from each network over IPv4 and IPv6 to ensure only the home
        # network over IPv4 and Tailscale can reach it.
        with subtest(f"SSH from {network} over {family} is {'open' if is_open else 'closed'}"):
            address = networks[network][family]["host"]
            # The host itself answers, so only the firewall can close the port.
            client.wait_until_succeeds(f"ping -c 1 -W 5 {address}", timeout=120)
            server.succeed(f"nc -z -w 5 {address} 22")
            connect = f"nc -z -w 10 {address} 22"
            if is_open:
                client.succeed(connect)
            else:
                client.fail(connect)
  '';
}
