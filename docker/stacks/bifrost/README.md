# Set up and run Bifrost

Before you rebuild a host, install its private age key and configure the [other credentials](#other-host-credentials).
To use Bifrost, connect to nginx at `127.0.0.1:4000`.

## Provision keys before rebuilding

For a new NixOS installation, copy the private age key to a USB drive as `<host>.txt`.
The [installer](../../../NIXOS_INSTALLATION.md) checks the key for the selected host and installs it.

For an existing system, use the procedure below.
The setting `myConfig.user.name` identifies the primary user.
The key path is relative to the home directory of that user.

| Host | Full path |
| --- | --- |
| `studio` | `/Users/selene/.config/sops/age/keys.txt` |
| `rwslaptop`, `gayming` | `/home/selene/.config/sops/age/keys.txt` |

1. Find the private age key for the host. Studio can have the original Linux keys in `~/.config/sops/age/provision/{rwslaptop,gayming}.txt`.
2. Use a secure connection to copy the key to the path in the table.
3. Set the directory permissions to `0700`.
4. Set the file permissions to `0600`.

Keep private keys out of Git and the Nix store.

## Other host credentials

On each host, do these steps.

1. Copy the GitLab client certificate to `~/certs/gitlab-at-rws-nl/git-rws-nl-mtls.pem`.
2. Run `az login` to create the Azure CLI cache at `~/.azure`.

Keep the certificate and cache out of Git.

## Back up the private keys

**If you lose all authorised private keys, you cannot recover the secrets.**
The recovery key can decrypt the Bifrost secrets independently of the host keys.
Each host still requires its local `keys.txt` file for sops-nix.

1. Save the complete Studio `keys.txt` file as a Document in 1Password.
2. Save the recovery key as a separate Document. The original path was `~/.config/sops/age/recovery.txt`.
3. Give each Document a name that identifies the key.
4. Back up other host keys as necessary.
5. Keep the 1Password Emergency Kit and account password accessible from another device.

A public key that starts with `age1` cannot decrypt the secrets.

### Test each backup

1. Download the backup from 1Password.
2. Replace the example path with the path to the downloaded key.
3. Run this command from the repository root.

   ```sh
   SOPS_AGE_KEY_FILE=/path/to/downloaded/recovery.txt nix shell nixpkgs#sops -c sops decrypt secrets/bifrost.json > /dev/null
   ```

An exit status of zero confirms that the key works. The command discards the decrypted data.

## Change credentials or public keys

[SOPS](https://github.com/Mic92/sops-nix) encrypts three credentials in `secrets/bifrost.json`.
The file `.sops.yaml` contains the public keys and encryption rules.
Run the applicable procedure from the repository root on Studio.

### Change a credential

1. Edit the encrypted file with this command.

   ```sh
   SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt nix shell nixpkgs#sops -c sops secrets/bifrost.json
   ```

2. Rebuild each host that uses the credential.

### Change the recipients

1. Update the public keys in `.sops.yaml`.
2. Apply the new list of recipients.

   ```sh
   SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt nix shell nixpkgs#sops -c sops updatekeys secrets/bifrost.json
   ```

3. Commit `.sops.yaml` and the encrypted `secrets/bifrost.json` together.

## Switch from the native service

If the old Bifrost service uses port 4000, stop that service before you start Compose.
The old data stays in `~/.local/share/bifrost`.
You can stop the werkwijze project on port 5000 and the staging project on port 5001 independently.

**WARNING. The command `docker compose down --volumes` deletes the project volumes.**
Use this command only to delete the stored data.

## Start Bifrost

Run the launcher as the primary user. The launcher starts the `nix-bifrost` Compose project.
The launcher sends decrypted credentials directly to Compose. You do not need an `.env` file.
Limit Docker daemon access to trusted administrators. They can read container environment variables.

| Platform | Start condition | Bifrost user and group |
| --- | --- | --- |
| NixOS | The system starts Docker at boot. Bifrost starts after Docker. | UID and GID of the primary user |
| Studio | The launchd agent starts at login. The agent starts Docker Desktop if necessary. | `0:0` |

A separate container sets the owner of the Bifrost data volume.
This container has no network access and mounts no host credentials.
Squid uses `13:13`. nginx uses `101:101`.
Squid blocks outgoing requests by default and publishes no ports.

### Check startup and configuration changes

- If startup fails, NixOS tries again every 30 seconds until startup succeeds.
- On Studio, launchd checks the configuration each hour. After a failure, launchd tries again every 30 seconds.
- When Docker restarts, the containers restart.
- On NixOS, sops-nix restarts the service when a credential changes.

The launcher writes the configuration without secrets to `~/.local/share/bifrost-compose/config.json`.
Docker Desktop can mount this file.
If the generated JSON changes, the launcher creates the containers again.
The launcher records `applied-config.sha256` only when Compose reports that the services run or pass their health checks.
After a failure, the next attempt creates the containers again, even if the local JSON already has the changes.

## Find the configuration files

| Location | Contents |
| --- | --- |
| `modules/software/bifrost.nix` | Primary user, SOPS secrets, rotation hooks, and launchers for NixOS and Darwin |
| This directory | Compose stack and startup code |
| `docker/bifrost/config.json` | Azure deployments and pricing aliases |
| `lib/ai` | Local Basalt model configuration |

The launcher uses the Azure configuration directly.
OpenCode reads costs and token limits from `/v1/models`.
Docker and OpenCode have separate Nix features.

Keep `credentials.json` next to `start.py`. The file contains credential names only.
The Nix module and the launcher use the same order.
Supply the Compose file, generated configuration, and port as the first three arguments.
Then supply one secret file path for each name in `credentials.json`, in the specified order.
