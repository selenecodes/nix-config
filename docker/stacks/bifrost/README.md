# Set up and run Bifrost

Before rebuilding a host, [install its age key](#provision-keys-before-rebuilding)
and [set up its GitLab and Azure credentials](#other-host-credentials).

## Where to make changes

- Use `modules/software/bifrost.nix` to change the host user, SOPS secrets,
  secret rotation hooks, or NixOS and Darwin launchers. Docker and OpenCode
  have their own Nix features.
- Use this directory to change the Compose stack or its startup code.
- Use `docker/bifrost/config.json` to change Azure deployments and pricing
  aliases. The Nix launcher uses this file directly. OpenCode reads costs and
  token limits from Bifrost's `/v1/models` endpoint. Use `lib/ai` for the
  local Basalt model configuration.

Keep `credentials.json` beside `start.py`. It lists credential names in the
order expected by both the Nix module and the launcher. Pass the Compose
file, generated config, and port first, then the secret-file paths in that order.

[SOPS](https://github.com/Mic92/sops-nix) keeps the three credentials encrypted
in `secrets/bifrost.json`. The launcher passes decrypted values to Compose
when it starts, so you can skip creating an `.env` file. Limit access to
the Docker daemon to trusted administrators, who can read container
environment variables.

## Provision keys before rebuilding

Copy each computer's own private age key to the path below before rebuilding.
The configuration uses `myConfig.user.name` to choose the primary user
and looks for `keys.txt` in that user's `.config/sops/age/` directory.

| Host | Key path |
| --- | --- |
| `studio` | `/Users/selene/.config/sops/age/keys.txt` |
| `rwslaptop`, `gayming` | `/home/selene/.config/sops/age/keys.txt` |

If you set up the Linux keys on Studio, check
`~/.config/sops/age/provision/{rwslaptop,gayming}.txt` for the original copies.
Transfer each key privately. Set the directory permissions to `0700` and
the file permissions to `0600`. Keep private keys out of Git and the Nix store.

For a fresh NixOS installation, put the identity on a USB stick as `<host>.txt`. `install.sh` checks
that it belongs to the host and puts it in place. See the
[installation guide](../../../NIXOS_INSTALLATION.md).

Recipients are listed in `.sops.yaml`. This file contains public keys and
encryption rules and should remain committed alongside the encrypted secrets.
To change credentials on Studio, use
`SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt nix shell nixpkgs#sops -c sops secrets/bifrost.json`
and rebuild affected machines. After changing recipients, run
`SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt nix shell nixpkgs#sops -c sops updatekeys secrets/bifrost.json`
and commit both `.sops.yaml` and the updated encrypted file.

## Back up identities

Save Studio's complete `keys.txt` and the recovery identity (initially generated
at `~/.config/sops/age/recovery.txt`) as separate, clearly labelled Document
items in 1Password. Back up other host identities there as needed. Save the
complete private-key files, not just their public `age1…` recipients.
The recovery recipient is already included in `.sops.yaml` for the Bifrost
secrets, so it can recover them independently of a particular host identity.

Keep the 1Password Emergency Kit and account password accessible independently
of Studio. Download each backup and verify it can decrypt the encrypted file
before relying on it. To verify a downloaded recovery identity without
displaying or saving plaintext, replace the example path below:

```sh
SOPS_AGE_KEY_FILE=/path/to/downloaded/recovery.txt nix shell nixpkgs#sops -c sops decrypt secrets/bifrost.json > /dev/null
```

A successful exit confirms decryption. The local `keys.txt` is still required
on each host for sops-nix; 1Password is the backup, not the runtime key source.
Losing every authorized private identity makes the encrypted secrets
unrecoverable.

## Other host credentials

On each host, put the GitLab client certificate at
`~/certs/gitlab-at-rws-nl/git-rws-nl-mtls.pem`. Run `az login` on that host
to set up the Azure CLI cache at `~/.azure`. Keep both out of Git.

## What happens when Bifrost starts

The launcher runs the `nix-bifrost` Compose project. Connect through nginx
at `127.0.0.1:4000`. Outbound requests pass through a separate Squid proxy
that blocks traffic by default and publishes no ports.

| Platform | When it starts | User inside containers |
| --- | --- | --- |
| NixOS | At boot, after Docker starts | The launcher's UID and GID |
| Studio | After login, through a launchd agent that starts Docker Desktop if needed | `0:0` |

Run the launcher as the primary user. Before startup, a container with no
network access sets ownership of the Bifrost data volume without mounting
host credentials. Squid and nginx keep their fixed IDs (`13:13` and `101:101`).

The launcher writes its non-secret config to
`~/.local/share/bifrost-compose/config.json` so Docker Desktop can mount it.
Containers restart when Docker restarts. If Docker or the secrets are still
unavailable, NixOS retries every 30 seconds without a retry limit and stops
retrying once the launch succeeds. On Studio, launchd checks every hour
and retries failed launches every 30 seconds.

On startup, the launcher recreates containers when the generated JSON
changes. On NixOS, sops-nix also restarts the service after credential
rotation. The launcher writes `applied-config.sha256` only after Compose
reports that services are running or healthy. If startup fails, the next
attempt recreates the containers even if the host JSON is already up to date.

## Switch from the native service

The previous native Bifrost state at `~/.local/share/bifrost` is left intact.
When switching an existing machine, stop the old native service before
starting this stack if it still occupies port 4000. The werkwijze Compose
project on 5000 and the staging project on 5001 can be stopped independently;
do not use `docker compose down --volumes` unless you intentionally want to
delete their state.
