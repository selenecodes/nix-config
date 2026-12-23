# Bifrost Compose deployment

`modules/software/bifrost.nix` owns the Nix deployment: host-user selection,
sops secrets, rotation hooks, and the NixOS/Darwin launchers. This directory
owns the standalone Compose stack and its startup implementation. Docker
provisioning and OpenCode configuration remain independent Nix features.

`credentials.json` is the ordered list of credential names shared by the Nix
module and `start.py`; it contains no secret values. Keep it beside `start.py`.
The startup arguments remain Compose file, generated config, port, and one
secret-file path per credential in that order.

`docker/bifrost/config.json` is the single source for Azure deployments and
pricing aliases. The Nix launcher uses it without a model-catalog projection;
OpenCode discovers costs and token limits from Bifrost's `/v1/models`.
`lib/ai` owns only the local Basalt model configuration.

The three runtime credentials are encrypted in `secrets/bifrost.json` using
[sops-nix](https://github.com/Mic92/sops-nix). No plaintext `.env` is committed
or needed: the service passes decrypted values directly to Docker Compose at
runtime. Treat Docker daemon access as privileged: container environment values
are accessible to Docker administrators.

## Provision keys before rebuilding

Age identities were generated for `studio`, `rwslaptop`, `gayming`, and recovery.
The configuration expects each host's private identity at
`${primaryUser.home}/.config/sops/age/keys.txt`. The primary user comes from
`myConfig.user.name` on every host. Current paths:

- Studio: `/Users/selene/.config/sops/age/keys.txt`.
- rwslaptop and gayming: `/home/selene/.config/sops/age/keys.txt`.

The Linux identities were initially staged on Studio at
`~/.config/sops/age/provision/{rwslaptop,gayming}.txt`. Transfer each identity
**privately** to the matching host, with directory mode `0700` and file mode
`0600`, *before* running `nixos-rebuild switch` there. These staging locations
describe the initial setup, not a guarantee that the files are still present.
Never add private identities to Git or the Nix store.

For a fresh NixOS installation, `install.sh` accepts the identity's source path
as its second argument, or prompts for it if omitted:

```sh
sudo ./install.sh rwslaptop /mnt/my-usb/rwslaptop.txt
```

The installer validates the file before disk operations, stages a private copy
in the live system's `/run` tmpfs so mounting over `/mnt` does not hide it, and
copies it into the installed system after `nixos-install`, before reboot or
the first `nixos-rebuild switch`. The username, home directory, and key path
are read from the selected host's evaluated configuration. The destination
is owned by that user's installed UID and primary GID, with
`0700` permissions on the `sops` and `age` directories and `0600` on `keys.txt`.
The temporary copy is removed on exit; the original backup is left untouched.
Provide the matching host identity, not the recovery backup.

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

The GitLab client PEM is independently managed at
`~/certs/gitlab-at-rws-nl/git-rws-nl-mtls.pem` on **each** host, and the
Azure CLI cache at `~/.azure` must be initialized with `az login` on each host.
Neither is copied to the repository.

On gayming, both belong to the `bifrost` user instead, whose home is
`/var/lib/bifrost`. See [Rootless Podman](#rootless-podman-on-gayming).

## Rootless Podman on gayming

On hosts in `podmanHosts` (`modules/software/bifrost.nix`), the stack runs in
rootless Podman as the system user `bifrost`. That user owns the decrypted
secrets, the Azure login and the GitLab certificate, so programs that run as the
primary user cannot read them. Clients still use `127.0.0.1:4000`.

Set up a host once, after its first switch:

```sh
cd /
sudo -u bifrost -H "$(command -v az)" login --use-device-code
sudo install -D -o bifrost -g bifrost -m 0600 \
  ~/certs/gitlab-at-rws-nl/git-rws-nl-mtls.pem \
  /var/lib/bifrost/certs/gitlab-at-rws-nl/git-rws-nl-mtls.pem
```

The service retries every 30 seconds. The old Docker containers keep serving until
both credentials are there. Then they are removed, and the new stack is built and
started. The first build takes a few minutes, and the gateway is offline meanwhile.

To keep the usage logs and dashboard settings, copy the old data volume once the new
stack runs:

```sh
umask 077 # The copy may contain credentials.
sudo systemctl stop bifrost-compose
sudo docker run --rm --volume nix-bifrost_bifrost-data:/data:ro \
  docker.io/library/alpine tar -C /data -c . > /tmp/bifrost-data.tar
bifrost-podman volume import nix-bifrost_bifrost-data - < /tmp/bifrost-data.tar
rm /tmp/bifrost-data.tar
sudo systemctl start bifrost-compose
```

`bifrost-podman` runs Podman as the `bifrost` user, for example
`bifrost-podman ps` or `bifrost-podman logs nix-bifrost`.

To roll back, switch to the previous generation. Stopping the new service frees the
port, and the old service starts the Docker containers with their own volume.

Podman differs from Docker in three ways that this stack handles:

- `start.py` builds the images with Podman, because Compose would start BuildKit
  in a container.
- Root inside a container is the `bifrost` user on the host, so Bifrost and the
  GitLab sidecar run as `0:0`.
- Containers reach the host at `169.254.1.2`. The egress policy allows that one
  link-local address, and only for hostnames in the configuration.

## Runtime

The system launcher starts the `nix-bifrost` Compose project on
`127.0.0.1:4000` through a dedicated nginx ingress proxy. Outbound traffic uses
a separate default-deny Squid egress proxy with no published ports.
NixOS starts the project at boot after Docker; Studio uses a launchd agent
after login and starts Docker Desktop if needed.
The containers are configured to restart when the Docker daemon restarts.
The launcher selects its user's UID/GID on native Linux Docker and `0:0`
inside Docker Desktop. Run it as the primary user, not with `sudo`.
A network-disabled initialization container adjusts the Bifrost data volume's
ownership before startup; it never mounts host credentials. Squid and nginx
retain their fixed identities (`13:13` and `101:101`).
The launcher retries startup if Docker or secrets are not yet ready.
NixOS service retries failed launches every 30 seconds without a start-limit
cutoff. A successful launch remains active; it does not redeploy every 30 seconds.
The generated *non-secret* config is materialized at
`~/.local/share/bifrost-compose/config.json` because Docker Desktop cannot
bind-mount `/nix/store` paths. The launcher never creates `.env`.

The launcher reconciles Compose changes on startup. A changed generated JSON
triggers container recreation; NixOS restarts the service when sops-nix rotates
a credential. On macOS the launchd agent rechecks hourly and retries a failed
launch every 30 seconds.
The launcher records `applied-config.sha256` only after Compose reports that
the services are running or healthy. A failed deployment stays pending and
forces recreation on the next attempt, even if the host JSON already changed.

The previous native Bifrost state at `~/.local/share/bifrost` is left intact.
When switching an existing machine, stop the old native service before
starting this stack if it still occupies port 4000. The werkwijze Compose
project on 5000 and the staging project on 5001 can be stopped independently;
do not use `docker compose down --volumes` unless you intentionally want to
delete their state.
