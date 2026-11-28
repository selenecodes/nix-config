# Bifrost Compose deployment

The three runtime credentials are encrypted in `secrets/bifrost.json` using
[sops-nix](https://github.com/Mic92/sops-nix). No plaintext `.env` is committed
or needed: the service passes decrypted values directly to Docker Compose at
runtime. Treat Docker daemon access as privileged: container environment values
are accessible to Docker administrators.

## Provision keys before rebuilding

Age identities were generated for `studio`, `rwslaptop`, `gayming`, and offline
recovery. On studio the private key lives at
`~/.config/sops/age/keys.txt`; the other two keys are currently staged locally
at `~/.config/sops/age/provision/{rwslaptop,gayming}.txt`. Transfer each of
those **privately** to the matching host as
`/home/selene/.config/sops/age/keys.txt`, with directory mode `0700` and
file mode `0600`, *before* running `nixos-rebuild switch` there. Never add
private identities to Git or the Nix store. Back up the recovery identity
from `~/.config/sops/age/recovery.txt` to a safe place independent of studio.

Recipients are listed in `.sops.yaml`. To change credentials on studio, use
`SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt nix shell nixpkgs#sops -c sops secrets/bifrost.json`
and rebuild affected machines. The current encrypted values were
imported from werkwijze's local `.env` without writing a plaintext copy here.

The GitLab client PEM is independently managed at
`~/certs/gitlab-at-rws-nl-cert/git-rws-nl-mtls.pem` on **each** host, and the
Azure CLI cache at `~/.azure` must be initialized with `az login` on each host.
Neither is copied to the repository.

The system launcher starts the `nix-bifrost` Compose project on
`127.0.0.1:4000`. NixOS starts it at boot after Docker;
studio uses a launchd agent after login and starts Docker Desktop if needed.
The containers are configured to restart when the Docker daemon restarts.
The launcher retries startup if Docker or secrets are not yet ready. The
generated *non-secret* config is materialized at
`~/.local/share/bifrost-compose/config.json` because Docker Desktop cannot
bind-mount `/nix/store` paths. The launcher never creates `.env`.

The launcher reconciles Compose changes on startup. A changed generated JSON
triggers container recreation; NixOS restarts the service when sops-nix rotates
a credential. On macOS the launchd agent rechecks hourly.

The previous native Bifrost state at `~/.local/share/bifrost` is left intact.
When switching an existing machine, stop the old native service before
starting this stack if it still occupies port 4000. The werkwijze Compose
project on 5000 and the staging project on 5001 can be stopped independently;
do not use `docker compose down --volumes` unless you intentionally want to
delete their state.
