{lib, ...}: let
  username = "selene";
in {
  nixos.configurations.gayming.module = {pkgs, ...}: {
    myConfig.user.name = username;

    networking = {
      networkmanager.enable = true;
      nftables.enable = true;
      firewall.enable = true;
    };

    # Reach network-online.target once any connection is up instead of waiting
    # for every autoconnect device (wired + wifi) to settle. Wired DHCP on enp12s0
    # lands ~33s after link-up (switch-port spanning tree); wifi is up much sooner.
    systemd.services.NetworkManager-wait-online.serviceConfig.ExecStart = [
      ""
      "${pkgs.networkmanager}/bin/nm-online -q"
    ];

    # Bifrost and Basalt still start Docker and wait for connectivity in the
    # background. Don't make multi-user.target wait for DHCP via Docker too.
    virtualisation.docker.enableOnBoot = false;

    # Give the MT7922 and headphones time to resume before BlueZ reconnects.
    hardware.bluetooth.settings.Policy.ResumeDelay = 5;

    systemd.services.wake-on-lan = {
      description = "Enable wake on LAN";
      wantedBy = ["multi-user.target"];
      after = ["network-pre.target"];
      before = ["network.target"];
      path = [pkgs.ethtool];
      serviceConfig.Type = "oneshot";
      script = ''
        for interface in /sys/class/net/*; do
          interface="''${interface##*/}"
          [ "$interface" = "lo" ] && continue
          ethtool -s "$interface" wol g || true
        done
      '';
    };

    users.users.${username} = {
      extraGroups = ["wheel" "networkmanager" "input" "docker" "audio" "gamemode" "video" "render" "plugdev" "i2c"];
      openssh.authorizedKeys.keys = [
        "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQC7XD47kGwOQQetoxcQOb4TvoqNyNc7LopmaRTkrsxyt7AAtArHIHhX1107tnSfmArgAYf4PPxonoiNfzO5i0HiT11zy9JK1CbrwIWN87zSW1npl9kaQowXMbWC+2OeixTPRIaOh5l6rsUQbuJBZUaHghznXFqtWZpoyhuHub7hOaFahun3ySoAz9gtKz0cuA+g5JxkoqG/mzr+y11iVR1Tn+n0jqRQPPodOehKHYLnQJT5fEvyVHP459qMWgICPPtHl4+YuwO4hBiUpZvHikOeYsDl0cplc8uGHzn95dxs1zfxStCYesdGn7maEFvfREgw8cNOzRh5WGRJJDbkqQiKbPYkD9TjOTNorysJaS3cE4BIeRQFraJRinWRiMvVTsVSXI/XD+CT1WjP/IyYcsNfFbgbsljssVZceMGxmUkE3i9STB8t+RqhXg05JO87bCAofzPlPLskHGBqsM1eS/1QItadXeKS2ttu0agpdo0/i2O1PjEABYnVE/zhvJ/mqjc= seleneblok@Selenes-Mac-Studio.local"
      ];
    };

    hardware.i2c.enable = true;

    security.sudo.wheelNeedsPassword = true;

    home-manager = {
      users.${username} = {
        home = {
          stateVersion = "26.05";
          file.".face".source = ../../../assets/avatars/yachiyo.png;
        };
        xdg.configFile."caelestia/hypr-user.lua".text = lib.mkAfter ''
          -- ====================================
          -- Katrina monitor
          -- ====================================
          hl.monitor({
            output = "desc:Dell Inc. DELL SE2722HX C837LW3",
            mode = "1920x1080@60.000",
            position = "0x0",
            scale = 1,
          })

          -- ====================================
          -- Selene monitors
          -- ====================================
          hl.monitor({
            output = "desc:ASUSTek COMPUTER INC ASUS PA279 0x0000C171",
            mode = "3840x2160@59.997",
            position = "0x0",
            scale = 1,
          })

          hl.monitor({
            -- Alienware AW3926QW: native ultrawide resolution at maximum refresh.
            output = "DP-3",
            mode = "5120x2160@165",
            position = "auto",
            scale = 1,
            -- Fullscreen HDR needs 10-bit output; keep the desktop in sRGB.
            bitdepth = 10,
            cm = "srgb",
          })
        '';
      };
    };

    system.stateVersion = "25.11";
  };
}
