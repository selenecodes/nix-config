# Vicinae: the launcher, clipboard history and emoji picker on every host.
_: let
  linuxHosts = ["gayming" "rwslaptop"];

  # Vicinae can't save changes made in its own settings window, because
  # settings.json is a read-only link into the Nix store. Change it here.
  settings = {
    telemetry.system_info = false;
    theme = {
      dark.name = "catppuccin-frappe";
      light.name = "catppuccin-latte";
    };
  };

  # Script commands show up in Vicinae's root search. They replace the Raycast
  # extensions and are the same on every host where the platform allows it.
  scriptsFor = {
    lib,
    pkgs,
    vicinae,
  }: let
    inherit (pkgs.stdenv.hostPlatform) isDarwin;

    # Vicinae kills a silent script after 10 seconds and closes its window when
    # the script exits, so pickers run detached and open just after that.
    script = {
      title,
      icon,
      runtimeInputs ? [],
      text,
    }: let
      body = pkgs.writeShellApplication {
        name = "vicinae-script";
        inherit runtimeInputs text;
      };
    in {
      executable = true;
      text = ''
        #!${pkgs.runtimeShell}
        # @vicinae.schemaVersion 1
        # @vicinae.title ${title}
        # @vicinae.icon ${icon}
        # @vicinae.mode silent
        (sleep 0.3; exec ${lib.getExe body}) >/dev/null 2>&1 &
        echo ${lib.escapeShellArg title}
      '';
    };

    pick = placeholder: "${vicinae} dmenu --no-section --placeholder ${lib.escapeShellArg placeholder}";

    cleanshot = lib.mapAttrs' (command: title:
      lib.nameValuePair "cleanshot-${command}" (script {
        title = "CleanShot: ${title}";
        icon = "📸";
        text = ''/usr/bin/open "cleanshot://${command}"'';
      })) {
      all-in-one = "All-in-One";
      capture-area = "Capture Area";
      capture-window = "Capture Window";
      capture-fullscreen = "Capture Fullscreen";
      scrolling-capture = "Scrolling Capture";
      capture-text = "Capture Text";
      record-screen = "Record Screen";
      open-history = "Open History";
    };
  in
    {
      kill-process = script {
        title = "Kill Process";
        icon = "💀";
        runtimeInputs = lib.optional (!isDarwin) pkgs.procps;
        # Own processes only, busiest first.
        text = ''
          choice=$(
            ps -xo pcpu=,pid=,comm= | sort -rn |
              awk '{ pid = $2; $1 = $2 = ""; sub(/^ +/, ""); print $0 " (" pid ")" }' |
              ${pick "Kill a process"}
          )
          pid=''${choice##*\(}
          kill "''${pid%\)}"
        '';
      };

      audio-output = script {
        title = "Switch Audio Output";
        icon = "🔊";
        runtimeInputs =
          if isDarwin
          then [pkgs.switchaudio-osx]
          else [pkgs.jq pkgs.pulseaudio];
        text =
          if isDarwin
          then ''
            device=$(SwitchAudioSource -a -t output | ${pick "Switch audio output"})
            SwitchAudioSource -t output -s "$device"
          ''
          else ''
            sinks=$(pactl --format=json list sinks)
            index=$(jq -r '.[].description' <<<"$sinks" | ${pick "Switch audio output"} --format index)
            pactl set-default-sink "$(jq -r --argjson i "$index" '.[$i].name' <<<"$sinks")"
          '';
      };

      bluetooth = script {
        title = "Toggle Bluetooth Device";
        icon = "🎧";
        runtimeInputs =
          if isDarwin
          then [pkgs.blueutil pkgs.jq]
          else [pkgs.bluez];
        text =
          if isDarwin
          then ''
            devices=$(blueutil --paired --format json)
            index=$(jq -r '.[] | (if .connected then "● " else "○ " end) + .name' <<<"$devices" | ${pick "Connect or disconnect"} --format index)
            address=$(jq -r --argjson i "$index" '.[$i].address' <<<"$devices")
            if [ "$(blueutil --is-connected "$address")" = 1 ]; then
              blueutil --disconnect "$address"
            else
              blueutil --connect "$address"
            fi
          ''
          else ''
            # Lines look like "Device AA:BB:CC:DD:EE:FF Name".
            devices=$(bluetoothctl devices Paired)
            index=$(cut -d ' ' -f 3- <<<"$devices" | ${pick "Connect or disconnect"} --format index)
            address=$(sed -n "$((index + 1))p" <<<"$devices" | cut -d ' ' -f 2)
            if bluetoothctl info "$address" | grep -q 'Connected: yes'; then
              bluetoothctl disconnect "$address"
            else
              bluetoothctl connect "$address"
            fi
          '';
      };

      color-picker = script {
        title = "Pick Color";
        icon = "🎨";
        runtimeInputs = lib.optionals (!isDarwin) [pkgs.hyprpicker pkgs.wl-clipboard];
        text =
          if isDarwin
          then ''
            # The macOS color panel has an eyedropper; it returns 16-bit "r, g, b".
            /usr/bin/osascript -e 'tell me to activate' -e 'choose color' |
              awk -F ', *' '{ printf "#%02X%02X%02X", $1 / 257, $2 / 257, $3 / 257 }' |
              /usr/bin/pbcopy
          ''
          else "hyprpicker --autocopy";
      };
    }
    // lib.optionalAttrs isDarwin cleanshot;

  scriptFiles = args:
    args.lib.mapAttrs' (name: args.lib.nameValuePair "vicinae/scripts/${name}") (scriptsFor args);
in {
  repository.features = [
    {
      nixos = {
        targets = linuxHosts;
        # Vicinae types through /dev/uinput to paste into the active window.
        module = {config, ...}: {
          hardware.uinput.enable = true;
          users.users.${config.myConfig.user.name}.extraGroups = ["uinput"];
        };
      };
      homeManager = {
        targets = linuxHosts;
        module = {
          config,
          lib,
          pkgs,
          ...
        }: {
          programs.vicinae = {
            enable = true;
            systemd.enable = true;
            inherit settings;
          };

          xdg = {
            dataFile = scriptFiles {
              inherit lib pkgs;
              vicinae = lib.getExe config.programs.vicinae.package;
            };

            # hyprland-caelestia/theme.nix clears Caelestia's binds for these keys.
            configFile."caelestia/hypr-user.lua".text = lib.mkAfter ''

              -- Vicinae (see modules/software/vicinae.nix)
              local function toggle_vicinae()
                -- Like Caelestia's launcher, stay out of fullscreen games.
                local win = hl.get_active_window()
                if win and win.fullscreen > 1 then return end
                hl.dispatch(hl.dsp.exec_cmd("vicinae toggle"))
              end
              hl.bind("SUPER + SUPER_L", toggle_vicinae, { release = true })
              hl.bind("SUPER + Space", toggle_vicinae)
              hl.bind("SUPER + V", hl.dsp.exec_cmd("vicinae deeplink vicinae://launch/clipboard/history"))
              hl.bind("SUPER + Period", hl.dsp.exec_cmd("vicinae deeplink vicinae://launch/core/search-emojis"))
              hl.layer_rule({ match = { namespace = "vicinae" }, blur = true, ignore_alpha = 0, no_anim = true })
            '';
          };
        };
      };
    }
    {
      darwin = {
        targets = ["studio"];
        module.homebrew.casks = ["vicinae"];
      };
      # programs.vicinae only supports Linux, so write the same files directly.
      homeManager = {
        targets = ["studio"];
        module = {
          lib,
          pkgs,
          ...
        }: {
          xdg = {
            configFile."vicinae/settings.json".source =
              (pkgs.formats.json {}).generate "vicinae-settings" settings;
            dataFile = scriptFiles {
              inherit lib pkgs;
              vicinae = "/opt/homebrew/bin/vicinae";
            };
          };
        };
      };
    }
  ];
}
