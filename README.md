# nix-config

NixOS, nix-darwin and Home Manager configuration for three hosts, built from one
flake. Each file under `modules/` adds features to hosts by name; see
[`modules/framework`](modules/framework/README.md).

| Host | System | Notes |
| --- | --- | --- |
| `gayming` | NixOS desktop | [README](modules/hosts/gayming/README.md) |
| `rwslaptop` | NixOS work laptop | [README](modules/hosts/work-laptop/README.md) |
| `studio` | nix-darwin (Mac Studio) | |

## Install

- NixOS hosts: follow the [NixOS installation guide](NIXOS_INSTALLATION.md).
- `studio`: install [Nix](https://nixos.org/download/), clone this repository to
  `~/nix-config`, then bootstrap nix-darwin once:

  ```bash
  sudo nix run nix-darwin --extra-experimental-features "nix-command flakes" -- switch --flake ~/nix-config#studio
  ```

Secrets are sops-encrypted in `secrets/`; see the
[Bifrost stack README](docker/stacks/bifrost/README.md) for the age keys.

## Daily use

Run `just` recipes from the repository root (`just --list` shows all of them):

- `just build <host>`: switch the current system; shows the diff and asks first.
- `just preview <host>`: build and show the diff without activating.
- `just upgrade <host>`: update flake inputs, then switch.
- `just clean`, `just versions`, `just rollback`: manage generations.

## Testing

Mirror each `modules/<path>.nix` in `tests/<path>.nix`. For example, run
`just test software-git` to check Git on native hosts. Use `just option-docs`
to generate the host and framework references. See the
[contributor guide](tests/README.md) for test and option conventions.

Run `just test` for the nix-unit evaluation suite, or `just verify` for all
commit checks. Tests live in [`tests/`](tests/README.md) and also run through
`nix flake check`. `just hooks-install` installs a pre-commit secret scan
and runs `just verify` before each push. GitHub Actions runs the same checks on every pull request.
