{
  hyprlandCaelestia,
  inputs,
  ...
}: {
  repository.features = [
    (hyprlandCaelestia.nixos ({pkgs, ...}: {
      fonts.packages = with pkgs; [
        noto-fonts
        noto-fonts-cjk-sans
        noto-fonts-color-emoji
      ];
    }))
    (hyprlandCaelestia.homeManager (
      {
        pkgs,
        pkgsStable,
        ...
      }: let
        system = pkgs.stdenv.hostPlatform.system;
        shellPkgs = inputs.caelestia-shell.packages.${system};

        # The CLI needs ftxui 7, but nixpkgs-stable has 6.1. Build the unstable
        # recipe against stable's libraries. Remove once stable has ftxui 7.
        caelestiaCli = inputs.caelestia-shell.inputs.caelestia-cli.packages.${system}.default.override {
          ftxui = pkgsStable.callPackage "${inputs.nixpkgs}/pkgs/by-name/ft/ftxui/package.nix" {};
        };
      in {
        imports = [inputs.caelestia-shell.homeManagerModules.default];

        programs.caelestia = {
          enable = true;
          package = shellPkgs.with-cli.override {caelestia-cli = caelestiaCli;};
          systemd = {
            enable = false;
            target = "graphical-session.target";
          };
          settings = {
            general = {
              apps = {
                terminal = ["ghostty" "-e"];
                audio = ["pavucontrol"];
                explorer = ["thunar"];
              };
              idle = {
                lockBeforeSleep = true;
                inhibitWhenAudio = true;
                inhibitWhenCharging = false;
                timeouts = [
                  {
                    timeout = 180;
                    idleAction = "lock";
                    inhibitWhenAudio = false;
                    inhibitWhenCharging = false;
                    respectInhibitors = true;
                  }
                  {
                    timeout = 300;
                    idleAction = "dpms off";
                    returnAction = "dpms on";
                  }
                  {
                    timeout = 600;
                    idleAction = ["systemctl" "suspend"];
                  }
                ];
              };
            };
            bar = {
              persistent = true;
              showOnHover = false;
            };
            lock = {
              # The default screencopy background asks for a capture of an
              # output that vanished (monitor wake, resume, dock/lid), and
              # Hyprland then kills the shell, leaving its "lockscreen app
              # died" screen. Drop once upstream guards the capture:
              # https://github.com/caelestia-dots/shell/issues/2344
              useWallpaper = true;
              enableFprint = false;
              enableFaceAuth = false;
              triggerFaceAuthOnWake = false;
            };
            services.weatherUnits = "Celsius";
            session.commands = {
              logout = ["uwsm" "stop"];
              shutdown = ["systemctl" "poweroff"];
              hibernate = ["systemctl" "suspend"];
              reboot = ["systemctl" "reboot"];
            };
            session.icons.hibernate = "bedtime";
          };
          cli = {
            enable = true;
            package = caelestiaCli;
            # Read by the Hyprland dots; everything else lives in config.json.
            settings.toggles = {
              communication = {
                discord.enable = false;
                whatsapp.enable = false;
                signal = {
                  enable = true;
                  match = [{class = "signal";}];
                  command = ["signal-desktop"];
                  move = true;
                };
              };
              music = {
                spotify.enable = false;
                feishin.enable = false;
              };
              sysmon.btop = {
                enable = true;
                match = [
                  {
                    class = "com.github.aristocratos.btop";
                    title = "btop";
                    workspace.name = "special:sysmon";
                  }
                ];
                command = ["ghostty" "--class=com.github.aristocratos.btop" "-e" "btop"];
              };
              todo.todoist.enable = false;
            };
          };
        };

        # Shared by the shell and the CLI. The Home Manager module only writes
        # shell.json and cli.json.
        xdg.configFile."caelestia/config.json".text = builtins.toJSON {
          apps = {
            terminal = ["ghostty"];
            browser = ["zen-beta"];
            editor = ["zeditor"];
            fileExplorer = ["thunar"];
            audioSettings = ["pavucontrol"];
            shell = ["zsh"];
          };
          paths.wallpapersDir = "~/Pictures/Wallpapers";
          theme = {
            iconTheme = "Papirus-Dark";
            iconThemeLight = "Papirus-Light";
            iconThemeDark = "Papirus-Dark";
            targets = {
              terminal = true;
              hypr = true;
              discord = false;
              spicetify = false;
              pandora = false;
              fuzzel = true;
              btop = true;
              nvtop = false;
              htop = false;
              gtk = true;
              qt = true;
              warp = false;
              chromium = false;
              zed = false;
              cava = true;
            };
          };
        };

        services.polkit-gnome.enable = true;

        home.packages = with pkgs;
          [
            adw-gtk3
            cava
            ddcutil
            fastfetch
            hyprpicker
            papirus-icon-theme
            pavucontrol
            trash-cli
          ]
          # Quickshell is built against nixpkgs-stable's Qt (see the
          # caelestia-shell input), and Qt refuses plugins built for a newer
          # Qt, so the platform theme and style must come from the same set.
          ++ (with pkgsStable; [
            darkly
            qtengine
          ]);
      }
    ))
  ];
}
