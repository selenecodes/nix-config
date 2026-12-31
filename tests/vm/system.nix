# Listening ports and the permissions of sensitive files.
{
  hostConfig,
  feature,
  host,
  ...
}: let
  username = hostConfig.myConfig.user.name;
in {
  nodes.machine = {
    imports = [host (feature "software/tailscale.nix")];
    # The test framework's DHCP client listens too. The real host uses NetworkManager instead.
    networking.dhcpcd.enable = false;
  };

  # This test tests system at runtime to ensure the evaluated policy holds after boot.
  testScript = ''
    machine.start()
    # Without KVM, booting takes longer than the 5 minutes that the other commands wait.
    machine.wait_for_console_text("Reached target Multi-User System")
    machine.wait_for_unit("multi-user.target")
    machine.wait_for_unit("sshd.service")
    machine.wait_for_unit("tailscaled.service")

    # This test tests system behavior to ensure new services cannot silently expose ports.
    with subtest("only expected programs listen on the network"):
        expected = {
            ("tcp", "0.0.0.0:22", "sshd"),
            ("tcp", "[::]:22", "sshd"),
            # The kernel cuts off the name of Tailscale's wrapped program.
            ("udp", "0.0.0.0:${toString hostConfig.services.tailscale.port}", ".tailscaled-wra"),
            ("udp", "[::]:${toString hostConfig.services.tailscale.port}", ".tailscaled-wra"),
        }
        machine.wait_until_succeeds("ss -Huln | grep -qF [::]:${toString hostConfig.services.tailscale.port}")
        output = machine.succeed("ss -Htulnp")
        listening = set()
        for line in output.splitlines():
            fields = line.split()
            listening.add((fields[0], fields[4], fields[6].split('"')[1]))
        assert listening == expected, output

    # This test tests system behavior to ensure unprivileged users cannot modify policy.
    with subtest("sensitive files have the right owner and permissions"):
        expected_files = {
            "/etc/passwd": "644 root:root",
            "/etc/shadow": "640 root:shadow",
            "/etc/sudoers": "440 root:root",
            "/etc/ssh/ssh_host_ed25519_key": "600 root:root",
            "/etc/ssh/ssh_host_rsa_key": "600 root:root",
            "/root": "700 root:root",
            "/home/${username}": "700 ${username}:users",
            "/var/lib/tailscale": "700 root:root",
        }
        wrong = []
        for path, expected_mode in expected_files.items():
            actual = machine.succeed(f"stat -L -c '%a %U:%G' {path}").strip()
            if actual != expected_mode:
                wrong.append(f"{path} is {actual}, not {expected_mode}")
        assert not wrong, wrong

    # This test tests system behavior to ensure local accounts remain isolated.
    with subtest("the user cannot read secrets or become root without a password"):
        for path in ["/etc/shadow", "/etc/sudoers", "/etc/ssh/ssh_host_ed25519_key"]:
            machine.succeed(f"test -s {path}")
            machine.fail(f"runuser -u ${username} -- cat {path}")
        machine.succeed("runuser -u ${username} -- id -nG | grep -qw wheel")
        machine.fail("runuser -u ${username} -- sudo -n true")

    # This test tests system behavior to ensure shared folders are the only writable exceptions.
    with subtest("nobody can write to files in /etc and /var except in shared folders"):
        writable = machine.succeed(
            "find /etc /var -xdev \\( -type f -o -type d ! -perm -1000 \\) -perm -0002"
        )
        assert writable == "", writable
  '';
}
