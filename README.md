# nix-config

Use this repository to install, update, or test the configuration for these
three computers. One Nix flake provides all three configurations. Files under
[`modules/`](modules/framework/README.md) choose which computers get each feature.

| Host name | Computer | Guide |
| --- | --- | --- |
| `gayming` | NixOS gaming desktop | [Desktop setup](modules/hosts/gayming/README.md) |
| `rwslaptop` | NixOS work laptop | [Laptop setup](modules/hosts/work-laptop/README.md) |
| `studio` | Mac Studio running nix-darwin | See below |

## Install

For `gayming` or `rwslaptop`, follow the [NixOS installation guide](NIXOS_INSTALLATION.md).

For `studio`, install [Nix](https://nixos.org/download/) and clone this repository
to `~/nix-config`. Then set up nix-darwin:

```bash
sudo nix run nix-darwin --extra-experimental-features "nix-command flakes" -- switch --flake ~/nix-config#studio
```

SOPS encrypts the files in `secrets/`. Follow the
[Bifrost key setup guide](docker/stacks/bifrost/README.md#provision-keys-before-rebuilding)
to put the right age key on each computer.

## Preview, apply, or undo changes

Run these commands from the repository root. Use a host name from the table
in place of `<host>`.

| Command | What it does |
| --- | --- |
| `just preview <host>` | Builds the configuration and shows what would change. |
| `just build <host>` | Shows what would change and asks before applying it. |
| `just upgrade <host>` | Updates flake inputs, then applies the configuration. |
| `just versions` | Lists saved system versions (generations). |
| `just rollback` | Switches back to the previous version. |
| `just clean` | Cleans up old versions. |
| `just --list` | Lists all commands. |

## Check your changes

Run `just test` for the Nix evaluation tests or `just verify` for the full set
of checks. See the [test guide](tests/README.md) for individual commands,
including `nix flake check`.

Run `just hooks-install` to install a secret scan before commits and run
`just verify` before pushes. GitHub Actions also checks each pull request.
