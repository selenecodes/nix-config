# Configure Hyprland and Caelestia

Use the `hyprlandCaelestia` helper from `default.nix` in each child module.
This helper selects `gayming` and `rwslaptop` for all modules in this directory.

| File | Settings |
| --- | --- |
| `hyprland.nix` | Hyprland and UWSM |
| `greetd.nix` | The tuigreet session and the GNOME Keyring PAM hook |
| `portals.nix` | Hyprland and GTK desktop portals |
| `caelestia.nix` | Shell, desktop applications, and session services |
| `theme.nix` | Generated colours, upstream dotfiles, cursor, initial wallpaper, and setup service |

## Check the dependencies

The Neovim integration requires `programs.neovim.enable`.
The Zsh integration requires `programs.zsh.enable`.
Each integration checks the final value of its option.
Caelestia starts Zed with `zeditor`. Configure the Zed theme separately.

The required flake inputs are `caelestia-shell`, `caelestia-dots`, and `sweet-theme`.
The file `desktop/base.nix` supplies general desktop services independently.
Caelestia writes the application theme files and generates colours under `~/.config/hypr/scheme/`.

## Change how the modules load

In `flake.nix`, `import-tree` finds each Nix module under `modules/`.
This includes `default.nix` and each child module.
The file `default.nix` adds the shared helper to `_module.args`.

To replace recursive imports with one module, use these steps.

1. Create a parent module that imports each child module explicitly.
2. Specify the shared targets in the parent module.
3. Configure the root importer to load only the parent module from this directory.
4. Keep the parent, the children, and the `.interconnected` marker together.

## Remove the desktop configuration

1. Remove the Caelestia flake inputs.
2. Remove the `caelestia/hypr-user.lua` additions for each host.
3. Remove this directory.

The procedure preserves existing VS Code extension data.
