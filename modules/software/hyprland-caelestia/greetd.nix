{hyprlandCaelestia, ...}: {
  repository.features = [
    (hyprlandCaelestia.nixos ({
      pkgs,
      lib,
      ...
    }: {
      services.greetd = {
        enable = true;
        useTextGreeter = true;
        settings.default_session = {
          user = "greeter";
          # uwsm -g -1: don't wait for the system graphical.target, which is gated by
          # docker/network-online and has nothing to do with the desktop session.
          command = "${lib.getExe pkgs.tuigreet} --time --cmd ${lib.escapeShellArg "${lib.getExe pkgs.uwsm} start -g -1 -e -D Hyprland hyprland.desktop"}";
        };
      };

      # useTextGreeter sets Type=idle, which holds the greeter back up to 5s while
      # boot jobs (network-online, docker, ...) are still queued.
      systemd.services.greetd.serviceConfig.Type = lib.mkForce "simple";

      # Unlock gnome-keyring when greetd starts the desktop session.
      security.pam.services.greetd.enableGnomeKeyring = true;
    }))
  ];
}
