{
  lib,
  pkgs,
  ...
}: {
  # Preserve the existing Zen kernel, NVIDIA modules and 32-bit libraries.
  boot.kernelParams = ["init_on_free=1" "iommu.passthrough=0" "randomize_kstack_offset=on"];
  boot.kernel.sysctl = {
    "fs.suid_dumpable" = 0;
    "fs.protected_hardlinks" = 1;
    "fs.protected_symlinks" = 1;
    "kernel.kexec_load_disabled" = 1;
    "kernel.perf_event_paranoid" = 2;
    "net.ipv4.tcp_rfc1337" = 1;
    "net.ipv4.conf.all.accept_source_route" = 0;
    "net.ipv4.conf.default.accept_source_route" = 0;
    "net.ipv6.conf.all.accept_source_route" = -1;
    "net.ipv6.conf.default.accept_source_route" = -1;
    "net.ipv6.conf.*.accept_redirects" = 0;
  };
  systemd = {
    coredump.settings.Coredump = {
      Storage = "none";
      ProcessSizeMax = 0;
    };
    services = lib.genAttrs ["bifrost-compose" "basalt" "basalt-prepare" "docker-basalt" "docker"] (_: {enable = false;});
    sockets.basalt.enable = false;
    user.services.basalt-desktop-stop.enable = false;
  };
  security = {
    apparmor.enable = true;
    auditd.enable = true;
    audit = {
      enable = true;
      rules = [
        "-w /etc/passwd -p wa -k identity"
        "-w /etc/shadow -p wa -k identity"
        "-w /persist/private -p wa -k credentials"
      ];
    };
    sudo = {
      execWheelOnly = true;
      extraConfig = "Defaults timestamp_timeout=0";
      extraRules = lib.mkForce [
        {
          users = ["root"];
          commands = ["ALL"];
        }
        {
          groups = ["wheel"];
          commands = ["ALL"];
        }
      ];
    };
  };
  services = {
    resolved = {
      enable = true;
      settings.Resolve = {
        DNS = ["9.9.9.9#dns.quad9.net" "149.112.112.112#dns.quad9.net"];
        Domains = ["~."];
        DNSOverTLS = true;
        DNSSEC = true;
        LLMNR = false;
        MulticastDNS = false;
      };
    };
    fwupd.enable = true;
    timesyncd.enable = false;
    chrony = {
      enable = true;
      enableNTS = true;
      servers = ["time.cloudflare.com" "nts.netnod.se"];
    };
    openssh = {
      authorizedKeysInHomedir = false;
      settings = {
        AllowAgentForwarding = lib.mkForce false;
        AllowTcpForwarding = "no";
        AllowStreamLocalForwarding = "no";
        LoginGraceTime = 45;
        MaxAuthTries = 3;
        LogLevel = "VERBOSE";
      };
    };
  };
  # Membership in docker confers root access. Leave the gateway off until isolated.
  users.users.selene.extraGroups = lib.mkForce ["wheel" "audio" "video" "networkmanager" "render"];
  virtualisation.oci-containers.containers = lib.mkForce {};
  networking.firewall.extraInputRules = lib.mkForce "";
  virtualisation.docker.enable = lib.mkForce false;
  environment.systemPackages = [pkgs.lynis pkgs.kernel-hardening-checker pkgs.restic pkgs.mkpasswd];
  home-manager.users.selene.programs.zen-browser.profiles.personal.settings = {
    "privacy.trackingprotection.enabled" = true;
    "privacy.trackingprotection.fingerprinting.enabled" = true;
    "network.cookie.cookieBehavior" = 5;
    "dom.security.https_only_mode" = true;
    "toolkit.telemetry.enabled" = false;
    "datareporting.healthreport.uploadEnabled" = false;
  };
}
