# HoYoPlay launcher, added to Steam as a non-Steam game and run through Proton.
_: {
  repository.features = [
    {
      homeManager = {
        targets = ["gayming"];
        module = {
          lib,
          pkgs,
          ...
        }: {
          # HoYoPlay is a fixed-size window: tiling it leaves most of the tile
          # black and offsets the mouse. Match the title so Genshin still tiles
          # and goes fullscreen.
          xdg.configFile."caelestia/hypr-user.lua".text = lib.mkAfter ''

            -- HoYoPlay launcher (see modules/software/hoyoplay.nix)
            hl.window_rule({
              match = { class = "steam_app_[0-9]+", title = "^HoYoPlay$" },
              float = true,
              center = true,
            })
          '';

          # Wine prefix settings, applied to whichever Steam prefix holds HoYoPlay:
          # - Decorated=N: Wine draws the window itself instead of expecting a
          #   window manager title bar, which Hyprland never draws. Without it the
          #   content is shifted down, cut off, and the window can't be dragged.
          # - NoTrayItemsDisplay=1: hides Wine's fallback tray window, which shows
          #   up as an empty box because Hyprland has no X11 system tray.
          # - Dark frame colours: Wine keeps a 1288x724 window around HoYoPlay's
          #   1280x720 content and paints the leftover frame in the light default
          #   system colours, showing as white lines on the right and bottom.
          #   ButtonText is lightened so Wine dialogs stay readable.
          # Wine rewrites user.reg on exit, so skip while the launcher is running.
          home.activation.hoyoplayWinePrefix = lib.hm.dag.entryAfter ["writeBoundary"] ''
            # Appends the value lines missing from user.reg under a registry key.
            # Wine merges a repeated key section into the existing key on load.
            # Usage: hoyoplay_set_values <user.reg> <key> <value line>...
            hoyoplay_set_values() {
              local reg="$1" key="$2" missing=() line
              shift 2
              for line in "$@"; do
                # Look only inside the key's own sections; other keys can hold
                # the same value names (e.g. ThemeManager\Control Panel\Colors).
                HOYOPLAY_KEY="[$key] " HOYOPLAY_LINE="$line" ${pkgs.gawk}/bin/awk '
                  /^\[/ { inside = index($0, ENVIRON["HOYOPLAY_KEY"]) == 1 }
                  inside && $0 == ENVIRON["HOYOPLAY_LINE"] { found = 1; exit }
                  END { exit !found }
                ' "$reg" || missing+=("$line")
              done
              [ "''${#missing[@]}" -eq 0 ] && return 0
              run hoyoplay_append_key "$reg" "$key" "''${missing[@]}"
            }
            hoyoplay_append_key() {
              local reg="$1" key="$2"
              shift 2
              printf '\n[%s] %s\n' "$key" "$(${pkgs.coreutils}/bin/date +%s)" >> "$reg"
              printf '%s\n' "$@" >> "$reg"
            }
            for hoyoplay_reg in "$HOME"/.local/share/Steam/steamapps/compatdata/*/pfx/user.reg; do
              [ -d "''${hoyoplay_reg%/user.reg}/drive_c/Program Files/HoYoPlay" ] || continue
              if ${pkgs.procps}/bin/pgrep -f 'HoYoPlay' >/dev/null; then
                warnEcho "HoYoPlay is running; skipping Wine settings for $hoyoplay_reg"
                continue
              fi
              hoyoplay_set_values "$hoyoplay_reg" 'Software\\Microsoft\\Windows\\CurrentVersion\\Policies\\Explorer' \
                '"NoTrayItemsDisplay"=dword:00000001'
              hoyoplay_set_values "$hoyoplay_reg" 'Software\\Wine\\X11 Driver' \
                '"Decorated"="N"'
              hoyoplay_set_values "$hoyoplay_reg" 'Control Panel\\Colors' \
                '"ActiveBorder"="16 16 16"' \
                '"InactiveBorder"="16 16 16"' \
                '"ButtonAlternateFace"="16 16 16"' \
                '"ButtonFace"="16 16 16"' \
                '"ButtonHilight"="16 16 16"' \
                '"ButtonLight"="16 16 16"' \
                '"ButtonShadow"="0 0 0"' \
                '"ButtonDkShadow"="0 0 0"' \
                '"WindowFrame"="0 0 0"' \
                '"ButtonText"="220 220 220"'
            done
            unset -f hoyoplay_set_values hoyoplay_append_key
            unset hoyoplay_reg
          '';
        };
      };
    }
  ];
}
