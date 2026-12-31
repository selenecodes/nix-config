# Configuration framework

The framework turns `nixos.configurations` and `darwin.configurations` into flake outputs. It also projects the feature records from `repository.features` into each output.

`modules.nix` defines feature records and validates their targets. `nixos.nix` and `darwin.nix` build the system configurations. `eval-modules.nix` adapts deferred modules to the NixOS and nix-darwin evaluators. `formatter.nix` exposes Alejandra as the flake formatter for `nix fmt`.

## Repository invariants

Every system configuration must import the matching Home Manager module. The framework always assigns `home-manager.sharedModules`, even when no Home Manager feature targets the output. `modules/config/base/user.nix` imports that module, together with the primary user and the shared Home Manager settings, for every output.

NixOS and Darwin output names must be globally unique. A Home Manager facet targets an output by name without recording its platform. Reusing an output name on both platforms would apply that Home Manager facet to both systems.

Feature facets must use nonempty target lists. A facet can use `"*"` or explicit output names, but it cannot combine both forms. The framework rejects duplicate and unknown targets.

See [Feature targeting style](../../docs/refactors/feature-targeting.md) when adding or moving a feature.

## Declaring and documenting options

Keep host and Home Manager settings under `myConfig`. The framework owns
`nixos.configurations`, `darwin.configurations` and `repository.features`.
Use `lib.mkEnableOption` for ordinary off-by-default switches. Extend its
result with metadata when useful. Facet helpers pass deferred modules through
unchanged, so declare options directly with the standard library.

| Attribute | Use |
| --- | --- |
| `type` | Specify the narrowest compatible type. Use enums, ports, bounded integers, packages, paths, typed lists and submodules. Keep strings for SSH syntax that includes quotes or home expansion. |
| `default` | Choose a safe value or intentionally require a definition. The primary login and both fields of a selected facet are required. |
| `defaultText` | Show a readable equivalent for a derived default using `lib.literalExpression` or `lib.literalMD`. |
| `example` | Supply a realistic, typed value without credentials. Use literal expressions for imports and package selections. |
| `description` | Explain the effect, units, platform, dependencies, security tradeoffs and activation requirements when relevant. |
| `relatedPackages` | Reference actual package names or attribute paths in the platform package set. |
| `apply` | Reserve for documented, pure normalization after merging. Test the resulting value. |
| `internal` | Identify implementation details. The platform adapters supply `fn` and compute `evaluation`. |
| `visible` | Control rendering. False hides the internal feature registry and its descendants. Visibility provides no access control. |
| `readOnly` | Restrict a derived result such as `evaluation` to one definition. Preserve ordinary override and merge behavior elsewhere. |

For example, a feature can set `nixos.targets = ["gayming"];` and
`nixos.module.services.tailscale.enable = true;` in the same record.
Use module assertions for relationships such as wildcard exclusivity.
Check new constraints against all existing hosts and document compatibility
before narrowing valid input. User names and target names must contain a
non-whitespace character.

Run `just option-docs` or `nix build .#option-docs`. The directory contains
`framework.md` plus a Markdown file per native host and matching JSON files.
The host references include the Home Manager submodule and only applicable
system options. For example, the Linux-only Citrix switch belongs to
`rwslaptop.md`. CI builds the same derivation as `checks.<system>.option-docs`.

[Metadata checks](../../scripts/options.nix) inspect the evaluated namespaces
above, including nested and hidden fields. They check descriptions, loose
types, ordinary examples and related package paths. Review literal expressions,
complex examples, defaults, unselected facets and any new namespace manually.
Add new public namespaces to the renderer and a negative validation case
before using them.

### Scoped exceptions

- The host adapter forwards open-ended evaluator arguments and returns
  heterogeneous platform outputs. Only `args`, `fn` and `evaluation` under
  the two configuration maps may use these broad types.
- [Desktop D-Bus](../hosts/gayming/dbus.nix) extends two upstream options
  with `apply` only. Their original declarations supply the types and
  descriptions. The [suite](../../tests/hosts/gayming/dbus.nix) checks the
  combined system package and removal of duplicate Ghostty registration.

For another exception, record its exact option or file, rationale and
compensating test here. Limit any exemption in the corresponding check to
that scope. Document supported platforms and ownership in the
[test guide](../../tests/README.md) when adding a new test category.
