# nix-config

Use this repository to install, update, or test the configuration of three computers.
One Nix flake supplies all three configurations.

| Host name | Computer | Setup guide |
| --- | --- | --- |
| `gayming` | NixOS gaming desktop | [Desktop](modules/hosts/gayming/README.md) |
| `rwslaptop` | NixOS work laptop | [Laptop](modules/hosts/work-laptop/README.md) |
| `studio` | Mac Studio with nix-darwin | [Mac Studio](#install-nix-darwin-on-studio) |

## Install NixOS

**WARNING. A new installation erases the target disk.**
For `gayming` or `rwslaptop`, follow the [NixOS installation guide](NIXOS_INSTALLATION.md).
For an existing installation, use the [update commands](#update-a-host).

## Install nix-darwin on studio

1. Install [Nix](https://nixos.org/download/).
2. Clone this repository to `~/nix-config`.
3. [Install the private age key](docker/stacks/bifrost/README.md#provision-keys-before-rebuilding). SOPS uses this key to decrypt files in `secrets/`.
4. Run this command to install nix-darwin.

```bash
sudo nix run nix-darwin --extra-experimental-features "nix-command flakes" -- switch --flake ~/nix-config#studio
```

## Update a host

Run these commands from the repository root.
Replace `<host>` with the host name from the table above.

| Command | Function |
| --- | --- |
| `just preview <host>` | Builds the configuration and shows the proposed changes. |
| `just build <host>` | Shows the changes and asks for confirmation before activation. |
| `just upgrade <host>` | Updates the flake inputs and applies the configuration. |
| `just versions` | Lists saved system versions (generations). |
| `just rollback` | Activates the previous generation. |
| `just clean` | Removes old generations after confirmation. |
| `just --list` | Lists all available commands. |

## Change the configuration

Use the [module guide](modules/framework/README.md) to select the hosts for each feature.
Run `just test` to evaluate the configuration.
Run `just verify` for the complete set of [repository checks](tests/README.md).

To install the Git hooks, run `just hooks-install`.
The hooks check for secrets before each commit and run `just verify` before each push.
GitHub Actions checks each pull request.
