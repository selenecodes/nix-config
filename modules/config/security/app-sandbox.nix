# App sandbox: run chat and note apps so they only see their own files.
#
# Every app is off by default. See docs/app-sandbox.md to turn one on, for the
# limits, and for why browsers, Steam, Zed, Claude Desktop and Citrix are left alone.
{inputs, ...}: {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module = {
          config,
          lib,
          pkgs,
          ...
        }: let
          cfg = config.myConfig.security.appSandbox;
          home = config.users.users.${config.myConfig.user.name}.home;
          anyEnabled = cfg.signal.enable || cfg.slack.enable || cfg.obsidian.enable;

          # Returns the package with every program replaced by its sandboxed version.
          # Desktop files, icons and link handlers stay the same.
          sandbox = finalPkgs: {
            package,
            # Name the desktop portals know the app by. Needs three parts, like a Flatpak ID.
            appId,
            # The app's own settings and data, in ~/.config.
            configName,
            # Extra folders the app can read and write.
            folders ? [],
            # Microphone, speakers and webcam.
            calls ? false,
          }:
            (import "${inputs.nixpak}/modules" {
                inherit lib;
                pkgs = finalPkgs;
              } {
                config = {sloth, ...}: let
                  inHome = sloth.concat' sloth.homeDir;
                  inRuntimeDir = sloth.concat' sloth.runtimeDir;
                in {
                  app = {inherit package;};
                  flatpak = {inherit appId;};

                  # A proxy only lets the app reach the services below. The system bus is not
                  # reachable at all.
                  # See: https://github.com/flatpak/xdg-dbus-proxy
                  dbus.policies = {
                    # File picker, opening links, and screen sharing. Each asks you first or opens
                    # in another app.
                    # See: https://flatpak.github.io/xdg-desktop-portal/docs/
                    "org.freedesktop.portal.Desktop" = "talk";
                    # Access to the files you pick.
                    # See: https://flatpak.github.io/xdg-desktop-portal/docs/
                    "org.freedesktop.portal.Documents" = "talk";
                    # Notifications.
                    # See: https://specifications.freedesktop.org/notification-spec/latest/
                    "org.freedesktop.Notifications" = "talk";
                    # Tray icon.
                    # See: https://www.freedesktop.org/wiki/Specifications/StatusNotifierItem/
                    "org.kde.StatusNotifierWatcher" = "talk";
                  };

                  # The graphics driver, from /run/opengl-driver, and /dev/dri.
                  # See: https://github.com/nixpak/nixpak/blob/master/modules/gpu.nix
                  gpu.enable = true;

                  bubblewrap = {
                    # Close the app when its launcher closes.
                    # See: https://github.com/containers/bubblewrap/blob/main/bwrap.xml
                    dieWithParent = true;

                    sockets = {
                      # Windows. X11 is left out, because X11 apps can read each other's input.
                      # See: https://github.com/nixpak/nixpak/blob/master/modules/bubblewrap.nix
                      wayland = true;
                      # Sound and microphone.
                      # See: https://github.com/nixpak/nixpak/blob/master/modules/bubblewrap.nix
                      pulse = calls;
                    };

                    env = {
                      # Point at the sound socket itself. Its folder is not writable here, and
                      # PulseAudio clients give up when they cannot check it.
                      # See: https://www.freedesktop.org/wiki/Software/PulseAudio/Documentation/User/ServerStrings/
                      PULSE_SERVER = lib.mkIf calls (sloth.concat ["unix:" sloth.runtimeDir "/pulse/native"]);
                      # Open links through the portal, in the browser outside the sandbox.
                      # See: https://github.com/NixOS/nixpkgs/blob/master/nixos/modules/config/xdg/portal.nix
                      NIXOS_XDG_OPEN_USE_PORTAL = "1";
                    };

                    bind = {
                      dev =
                        # NVIDIA's driver needs its own devices. Missing ones are skipped.
                        # See: https://github.com/flatpak/flatpak/blob/main/common/flatpak-run.c
                        ["/dev/nvidia0" "/dev/nvidiactl" "/dev/nvidia-modeset" "/dev/nvidia-uvm" "/dev/nvidia-uvm-tools"]
                        # Webcams that are connected when the app starts.
                        # See: https://docs.kernel.org/userspace-api/media/v4l/open.html
                        ++ lib.optionals calls (map (n: "/dev/video${toString n}") (lib.range 0 3));

                      rw =
                        [
                          # A home folder of its own. It is on disk, so a file saved to an unexpected
                          # place is still there after the app closes.
                          [(sloth.mkdir (inHome "/.local/share/app-sandbox/${appId}")) sloth.homeDir]
                          # A runtime folder and /tmp, shared between copies of this app only. Opening a
                          # link starts the app again, and it must find the running copy here. If it
                          # cannot, two copies use the same database. The paths are the ones Flatpak
                          # uses, because Obsidian's command line tool looks there.
                          # See: https://github.com/chromium/chromium/blob/main/chrome/browser/process_singleton_posix.cc
                          [(sloth.mkdir (inRuntimeDir "/.flatpak/${appId}/xdg-run")) sloth.runtimeDir]
                          [(sloth.mkdir (inRuntimeDir "/.flatpak/${appId}/tmp")) "/tmp"]
                          # The settings and data the app already has.
                          (sloth.mkdir (inHome "/.config/${configName}"))
                          # Downloads. Pick files from other places with the file picker.
                          (inHome "/Downloads")
                          # Files picked with the file picker.
                          # See: https://flatpak.github.io/xdg-desktop-portal/docs/
                          [(inRuntimeDir "/doc/by-app/${appId}") (inRuntimeDir "/doc")]
                        ]
                        ++ folders;

                      # Settings that hold no secrets: fonts, themes, time zone, certificates and
                      # the user's name.
                      ro =
                        [
                          # Apps start helper programs through it.
                          "/bin/sh"
                          "/etc/fonts"
                          "/etc/group"
                          "/etc/localtime"
                          "/etc/passwd"
                          "/etc/profiles"
                          "/etc/ssl"
                          "/etc/zoneinfo"
                          "/run/current-system"
                          # Lets the graphics driver find the right card on machines with two.
                          "/sys/bus"
                          "/sys/class"
                          "/sys/dev"
                          "/sys/devices"
                        ]
                        ++ map inHome [
                          "/.config/fontconfig"
                          "/.config/gtk-3.0"
                          "/.config/gtk-4.0"
                          # Tells the app where Downloads is.
                          "/.config/user-dirs.dirs"
                          "/.icons"
                          "/.local/share/fonts"
                          "/.local/share/icons"
                          "/.local/share/themes"
                        ];
                    };
                  };
                };
              })
            .config
            .env;
        in {
          options.myConfig.security.appSandbox = {
            signal.enable = lib.mkEnableOption "the sandbox for Signal";
            slack.enable = lib.mkEnableOption "the sandbox for Slack, on hosts that install it";
            obsidian = {
              enable = lib.mkEnableOption "the sandbox for Obsidian";
              vaults = lib.mkOption {
                type = lib.types.listOf (lib.types.strMatching "/.*[^/]");
                default = [];
                example = ["/home/alice/Notes"];
                description = "Vault folders Obsidian can read and write, as full paths without a slash at the end.";
              };
            };
          };

          config = {
            # Notifications arrive through the portal, which finds the app's name and icon in a
            # desktop file named after its ID. Obsidian already has one. These stay out of the menu.
            # See: https://flatpak.github.io/xdg-desktop-portal/docs/
            environment.systemPackages =
              lib.optional cfg.signal.enable (pkgs.makeDesktopItem {
                name = "org.signal.Signal";
                desktopName = "Signal";
                icon = "signal-desktop";
                exec = "signal-desktop";
                noDisplay = true;
              })
              ++ lib.optional cfg.slack.enable (pkgs.makeDesktopItem {
                name = "com.slack.Slack";
                desktopName = "Slack";
                icon = "slack";
                exec = "slack";
                noDisplay = true;
              });

            assertions = [
              {
                assertion = cfg.obsidian.enable -> cfg.obsidian.vaults != [];
                message = "myConfig.security.appSandbox.obsidian.vaults must list your vault folders, or Obsidian cannot open them.";
              }
              {
                assertion = !lib.any (vault: lib.hasPrefix "${vault}/" "${home}/") cfg.obsidian.vaults;
                message = "myConfig.security.appSandbox.obsidian.vaults must not contain the whole home folder.";
              }
            ];

            # Replace the packages themselves, so every place that installs or starts an app
            # gets the sandboxed one.
            # See: https://nixos.org/manual/nixpkgs/stable/#chap-overlays
            nixpkgs.overlays = lib.mkIf anyEnabled [
              (final: prev:
                lib.optionalAttrs cfg.signal.enable {
                  signal-desktop = sandbox final {
                    package = prev.signal-desktop;
                    appId = "org.signal.Signal";
                    configName = "Signal";
                    calls = true;
                  };
                }
                // lib.optionalAttrs cfg.slack.enable {
                  slack = sandbox final {
                    package = prev.slack;
                    appId = "com.slack.Slack";
                    configName = "Slack";
                    calls = true;
                  };
                }
                // lib.optionalAttrs cfg.obsidian.enable {
                  obsidian = sandbox final {
                    package = prev.obsidian;
                    appId = "md.obsidian.Obsidian";
                    configName = "obsidian";
                    folders = cfg.obsidian.vaults;
                  };
                })
            ];

            # Start the file sharing part of the portal with the desktop. It must run before a
            # sandboxed app starts, or picked files are missing inside the sandbox. This is set on
            # the target, because NixOS would give the service itself a PATH without fusermount3.
            # See: https://www.freedesktop.org/software/systemd/man/latest/systemd.special.html
            systemd.user.targets = lib.mkIf anyEnabled {graphical-session.wants = ["xdg-document-portal.service"];};
          };
        };
      };
    }
  ];
}
