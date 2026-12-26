# Configure a host

1. Give the host a unique output name. Home Manager uses this name across NixOS and Darwin.
2. Import the applicable Home Manager module. The [user module](../config/base/user.nix) imports this module and configures the primary user.
3. Select the features for the host. Follow the [feature targeting guide](../../docs/refactors/feature-targeting.md).

The framework sets `home-manager.sharedModules` even when the host has no Home Manager features.
Each platform entry in a feature must have at least one target.
Use `"*"` alone or supply a list of unique output names.
The framework rejects unknown names.

## Find the framework code

The framework creates flake outputs from `nixos.configurations` and `darwin.configurations`.
For each output, the framework selects the applicable modules from `repository.features`.

| File | Function |
| --- | --- |
| `modules.nix` | Defines feature records and checks the targets. |
| `nixos.nix` and `darwin.nix` | Build the system configurations. |
| `eval-modules.nix` | Adapts deferred modules for NixOS and nix-darwin. |
| `formatter.nix` | Supplies Alejandra for `nix fmt`. |
