# Hyprland and Caelestia

These modules set up the desktop on `gayming` and `rwslaptop`. Use the
`hyprlandCaelestia` helper from `default.nix` in each child module so
they share one target list.

| File | What it configures |
| --- | --- |
| `hyprland.nix` | Hyprland and UWSM |
| `greetd.nix` | The tuigreet session and its GNOME Keyring PAM hook |
| `portals.nix` | The Hyprland and GTK desktop portals |
| `caelestia.nix` | The shell, desktop apps, and session services |
| `theme.nix` | Generated colours, upstream dotfiles, the cursor, the starting wallpaper, and the setup service |

## Integrations and dependencies

The Neovim and Zsh integrations check the final values of
`programs.neovim.enable` and `programs.zsh.enable`. Caelestia starts Zed
with `zeditor`. Configure the Zed theme separately.

The stack uses the `caelestia-shell`, `caelestia-dots`, and `sweet-theme`
flake inputs. Generic desktop services are configured separately in
`desktop/base.nix`. Caelestia writes its own app theme files and generates
colours under `~/.config/hypr/scheme/`.

## How the modules load

`import-tree` in `flake.nix` finds each Nix module under `modules/`.
It loads both `default.nix`, which adds the shared helper to `_module.args`,
and the child modules, which use the helper. Keep the children with
`default.nix` and the `.interconnected` marker so you can move or remove
them together.

## Change how the stack loads or remove it

To load the stack through one module, make that module import each child
explicitly and give them their shared targets. Update the root importer to
load only that module so it cannot also find the children individually.
Keep all of these files together.

To remove the stack, first remove the Caelestia inputs and each host's
`caelestia/hypr-user.lua` additions. Existing VS Code extension data stays
in place.
