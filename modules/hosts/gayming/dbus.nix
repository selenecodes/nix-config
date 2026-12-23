_: {
  nixos.configurations.gayming.module = {
    config,
    lib,
    pkgs,
    ...
  }: {
    # Ghostty is already visible in the per-user profile. Keep its systemd unit.
    config.home-manager.sharedModules = [
      ({pkgs, ...}: {
        options.dbus.packages = lib.mkOption {
          apply = lib.remove pkgs.ghostty;
        };
      })
    ];

    # NixOS registers both the system profile and individual packages. The
    # session bus also scans the profile through XDG_DATA_DIRS.
    options.services.dbus.packages = lib.mkOption {
      apply = packages: [
        (pkgs.buildEnv {
          name = "desktop-dbus";
          paths = lib.unique packages;
          pathsToLink = [
            "/etc/dbus-1/system.d"
            "/etc/dbus-1/session.d"
            "/share/dbus-1/system.d"
            "/share/dbus-1/session.d"
            "/share/dbus-1/system-services"
            "/share/dbus-1/services"
          ];
          postBuild = ''
            cd "$out/share/dbus-1"
            mv services all-services
            mkdir services
            for file in all-services/*.service; do
              if ! [[ "$file" -ef "${config.system.path}/share/dbus-1/services/''${file##*/}" ]]; then
                ln -s "../$file" services/
              fi
            done
          '';
        })
      ];
    };
  };
}
