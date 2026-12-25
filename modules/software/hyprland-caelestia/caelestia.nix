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
        lib,
        osConfig,
        pkgs,
        pkgsStable,
        ...
      }: let
        system = pkgs.stdenv.hostPlatform.system;
        shellPkgs = inputs.caelestia-shell.packages.${system};

        # Workaround: the fetched source has no .git, so setuptools-scm
        # can't detect a version. Remove once fixed upstream.
        patchedCli =
          inputs.caelestia-shell.inputs.caelestia-cli.packages.${system}.default.overridePythonAttrs
          (old: {
            preBuild =
              (old.preBuild or "")
              + ''
                export SETUPTOOLS_SCM_PRETEND_VERSION=0.0.0+g6b84ee5
              '';
          });
        yubikey = osConfig.myConfig.security.yubikey.pam;
      in {
        imports = [inputs.caelestia-shell.homeManagerModules.default];

        programs.caelestia = {
          enable = true;
          package =
            (shellPkgs.with-cli.override {
              caelestia-cli = patchedCli;
            }).overrideAttrs (old: {
              # The lock screen has its own PAM file instead of one in /etc/pam.d. Put the hardware
              # key before the password. Uses the same nixpkgs as the shell, which loads the module.
              prePatch =
                (old.prePatch or "")
                + lib.optionalString (lib.elem "lockscreen" yubikey.services) ''
                  sed -i '/^#%PAM-1.0$/a auth ${yubikey.control} ${pkgsStable.pam_u2f}/lib/security/pam_u2f.so authfile=/etc/u2f-mappings origin=pam://nix-config appid=pam://nix-config cue' assets/pam.d/passwd
                  grep -q pam_u2f assets/pam.d/passwd
                '';
            });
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
              enableHowdy = false;
              triggerHowdyOnWake = false;
            };
            paths.wallpaperDir = "~/Pictures/Wallpapers";
            services.useFahrenheit = false;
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
            package = patchedCli;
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
