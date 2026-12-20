let
  system = "x86_64-linux";
  username = "selene";
in {
  nixos.configurations.rwslaptop.module = {lib, ...}: {
    myConfig = {
      user.name = username;
      citrix.enable = true;
      displaylink.enable = true;
    };

    boot.loader = {
      systemd-boot.enable = true;
      systemd-boot.configurationLimit = 2;
      efi.canTouchEfiVariables = true;
    };

    users.users.${username}.extraGroups = ["wheel" "networkmanager" "input" "docker" "audio" "video" "render" "plugdev"];

    networking = {
      networkmanager.enable = true;
      nftables.enable = true;
      firewall.enable = true;
    };

    # Firmware updates (BIOS, Thunderbolt, dock) via `just firmware`; nothing installs automatically.
    services.fwupd.enable = true;

    zramSwap = {
      enable = true;
      algorithm = "zstd";
    };

    security.sudo.wheelNeedsPassword = true;
    home-manager = {
      users.${username} = {
        home = {
          stateVersion = "26.05";
          file.".face".source = ../../../assets/avatars/yachiyo.png;
        };
        xdg.configFile."caelestia/hypr-user.lua".text = lib.mkAfter ''
          hl.monitor({
            output = "eDP-1",
            scale = 1.5,
          })
        '';
      };
    };

    nixpkgs = {
      hostPlatform = system;
    };
    system.stateVersion = "26.05";
  };
}
