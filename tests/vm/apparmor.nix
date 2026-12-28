# The AppArmor profiles on a running system. Signal runs under Xvfb.
# Obsidian and Slack are stand-ins that run the command they are given.
{
  lib,
  pkgs,
  hostConfig,
  host,
  feature,
  ...
}: let
  username = hostConfig.myConfig.user.name;
  standIn = name: pkgs.writeShellScriptBin name ''exec "$@"'';
in {
  node.pkgs = lib.mkForce (pkgs.extend (_: prev: {
    obsidian = standIn "obsidian";
    signal-desktop = import ../../lib/signal-desktop.nix prev.signal-desktop;
    slack = standIn "slack";
  }));

  nodes.machine = {pkgs, ...}: {
    imports = [host (feature "config/security/apparmor.nix")];
    myConfig.security.apparmor.enforce = ["obsidian"];
    environment.systemPackages = [pkgs.obsidian pkgs.signal-desktop pkgs.xvfb-run pkgs.slack pkgs.bubblewrap pkgs.python3 pkgs.procps pkgs.util-linux];
    services.dbus.implementation = "broker";
    virtualisation = {
      # Starts on first use, so it does not slow down the boot.
      docker = {
        enable = true;
        enableOnBoot = false;
      };
      memorySize = 4096;
      diskSize = 6144;
    };
  };

  testScript = ''
    import shlex

    home = "/home/${username}"
    image = "${pkgs.dockerTools.buildImage {
      name = "busybox";
      tag = "test";
      copyToRoot = pkgs.pkgsStatic.busybox;
    }}"

    def connect(socket):
        return f"python3 -c 'import socket; socket.socket(socket.AF_UNIX).connect(\"{socket}\")'"

    def as_user(command):
        return f"su - ${username} -c {shlex.quote(command)}"

    machine.wait_for_unit("multi-user.target")

    with subtest("AppArmor runs next to the other security modules"):
        machine.succeed("systemctl is-active apparmor.service dbus-broker.service")
        modules = machine.succeed("cat /sys/kernel/security/lsm").strip().split(",")
        for module in ["landlock", "yama", "apparmor", "bpf"]:
            assert module in modules, f"{module} is not in {modules}"
        profiles = machine.succeed("cat /sys/kernel/security/apparmor/profiles")
        for profile in ["obsidian (enforce)", "signal-desktop (complain)", "slack (complain)"]:
            assert profile in profiles, profiles

    with subtest("The apparmor.d profiles attach in the Nix store and survive reload"):
        machine.succeed("systemctl reload apparmor.service")
        profiles = machine.succeed("cat /sys/kernel/security/apparmor/profiles")
        for name in ["findmnt", "lsblk", "top"]:
            assert f"{name} (complain)" in profiles, profiles
        machine.succeed("findmnt / && lsblk")
        machine.succeed("systemd-run --unit=profile-test ${pkgs.procps}/bin/top -b -d 30")
        machine.wait_until_succeeds("grep -F 'top (complain)' /proc/$(systemctl show -p MainPID --value profile-test)/attr/current")
        machine.succeed("systemctl stop profile-test")

    machine.succeed(as_user("mkdir -p ~/.ssh ~/.config/sops ~/notes && echo secret | tee ~/.ssh/id_test ~/.config/sops/key ~/notes/note"))

    with subtest("An enforced app cannot use private files"):
        assert "obsidian (enforce)" in machine.succeed(as_user("obsidian cat /proc/self/attr/current"))
        machine.succeed(as_user("obsidian cat ~/notes/note"))
        machine.succeed(as_user("obsidian touch ~/notes/new ~/.config/new"))
        machine.fail(as_user("obsidian cat ~/.ssh/id_test"))
        machine.fail(as_user("obsidian ls ~/.ssh"))
        machine.fail(as_user("obsidian mv ~/.ssh ~/moved"))
        machine.fail(as_user("obsidian mv ~/.config ~/moved"))
        machine.fail(as_user("obsidian ln ~/.ssh/id_test ~/linked"))
        machine.fail(as_user("obsidian sh -c 'cat ~/.config/sops/key'"))

    with subtest("A new mount does not get around the profile"):
        bind = "unshare --user --map-root-user --mount sh -c 'mount --bind ~/.ssh ~/notes && cat ~/notes/id_test'"
        machine.succeed(as_user(bind))
        machine.fail(as_user(f"obsidian {bind}"))

    with subtest("An enforced app cannot read the environment of other programs"):
        machine.succeed("systemd-run --unit=other --uid=${username} --setenv=TOKEN=secret sleep infinity")
        environ = "/proc/$(systemctl show --value --property=MainPID other)/environ"
        machine.succeed(as_user(f"cat {environ}"))
        machine.fail(as_user(f"obsidian cat {environ}"))

    with subtest("Other apps keep working and private files are logged"):
        machine.succeed(as_user("slack cat ~/.ssh/id_test"))
        machine.wait_until_succeeds(f"journalctl -b --grep 'apparmor=.*profile=\"slack\" name=\"{home}/.ssh/id_test\"'")

    with subtest("The bundled Signal executable runs under the upstream profile"):
        machine.succeed("readlink -f $(command -v signal-desktop) | grep -F /lib/signal-desktop/signal-desktop")
        machine.succeed(as_user("dbus-run-session -- xvfb-run -a signal-desktop > ~/signal.log 2>&1 < /dev/null &"))
        machine.wait_until_succeeds(f"test -s {home}/.config/Signal/sql/db.sqlite")
        machine.wait_until_succeeds("grep -Fx 'signal-desktop (complain)' /proc/$(pgrep -o -x signal-desktop)/attr/current")

    with subtest("Sandboxes still work, also inside an enforced app"):
        machine.succeed(as_user("unshare --user --map-root-user true"))
        machine.succeed(as_user("bwrap --unshare-all --ro-bind / / true"))
        machine.succeed(as_user("obsidian unshare --user --map-root-user true"))

    with subtest("Docker containers start without a profile, as before"):
        machine.wait_until_succeeds("docker info")
        machine.succeed(f"docker load --input {image}")
        label = machine.succeed("docker run --rm --network=none busybox:test cat /proc/self/attr/current")
        assert "unconfined" in label, label
        machine.succeed(as_user(connect("/run/docker.sock")))
        machine.fail(as_user(f"obsidian {connect('/run/docker.sock')}"))
        machine.succeed(as_user(f"slack {connect('/run/docker.sock')}"))

    with subtest("Name lookups through nscd still work"):
        machine.wait_for_unit("nscd.service")
        machine.succeed(as_user(f"obsidian {connect('/run/nscd/socket')}"))
        machine.succeed(as_user(f"slack {connect('/run/nscd/socket')}"))
  '';
}
