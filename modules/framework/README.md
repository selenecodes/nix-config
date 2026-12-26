# How the configuration framework works

The framework builds flake outputs from `nixos.configurations` and
`darwin.configurations`. For each output, it adds the modules from
`repository.features` that target that output.

| File | What it does |
| --- | --- |
| `modules.nix` | Defines feature records and checks their target lists. |
| `nixos.nix`, `darwin.nix` | Build the system configurations. |
| `eval-modules.nix` | Adapts deferred modules for NixOS and nix-darwin. |
| `formatter.nix` | Makes Alejandra available through `nix fmt`. |

## Rules for adding a host or feature

- Import the matching Home Manager module in every system configuration.
  The framework sets `home-manager.sharedModules` even when no feature
  targets that output through Home Manager. The shared [user module](../config/base/user.nix)
  imports Home Manager and sets up the primary user on every output.
- Give each NixOS and Darwin output a unique name across both platforms.
  Home Manager uses the name alone, so a duplicate would target both systems.
- Give each part of a feature (a facet) at least one target. Use either
  `"*"` or a list of known, unique output names.

Follow the [feature targeting guide](../../docs/refactors/feature-targeting.md)
when you add or move a feature.
