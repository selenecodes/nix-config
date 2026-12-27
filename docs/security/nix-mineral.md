# NixOS hardening

Both Linux hosts use the [nix-mineral compatibility preset](https://github.com/nix-community/nix-mineral/blob/main/presets/compatibility.nix).
The [local module](../../modules/config/security/nix-mineral.nix) re-enables upstream
module restrictions and records the exceptions. The [option reference](https://nix-community.github.io/nix-mineral/)
explains upstream settings. The CIS preset is separate and is not enabled.

The installer and impermanence manage mounts. The Nix daemon policy also covers
macOS and limits access to root and the primary user. Firewall rules stay with
the services that need them.

## Reviewing an update

Run `nix flake update nix-mineral` and review the revisions in `flake.lock`.
Check the upstream preset and module groups, including changes to the pinned
secureblue list. Run `just test` and `just check`. Inspect the generated rules
for each host, for example with:

```sh
nix eval --raw '.#nixosConfigurations.gayming.config.environment.etc."modprobe.d/nix-mineral_disable-kmodules.conf".text'
```

Use `just boot <host>` on one machine at a time. Keep a previous generation
available in the boot menu. After reboot, run `just security-report` and check
that `modprobe -n -v ksmbd` and `modprobe -n -v sctp` show the blocking command.
Check IPv4 connectivity, container networking, Bluetooth and suspend. Test keyboard and mouse input on both hosts, Tailscale
on gayming, and the dock, DisplayLink and Citrix on rwslaptop.
If the new generation fails, boot the previous one and revert the update.
