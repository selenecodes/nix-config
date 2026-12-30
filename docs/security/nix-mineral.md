# NixOS hardening

Both Linux hosts use the [CIS preset](https://github.com/nix-community/nix-mineral/blob/main/presets/cis.nix)
followed by the [compatibility preset](https://github.com/nix-community/nix-mineral/blob/main/presets/compatibility.nix).
The [local module](../../modules/config/security/nix-mineral.nix) re-enables upstream
module restrictions and records the exceptions. The [option reference](https://nix-community.github.io/nix-mineral/)
explains upstream settings. Compatibility wins where the presets overlap.
Local exceptions preserve container forwarding and Tailscale routing. Enabling
the preset does not establish CIS compliance.

CIS enables AppArmor and locks audit rules until reboot. Check loaded profiles
with `sudo aa-status` and audit status with `sudo auditctl -s`. Shells that honor
`TMOUT` log out after 15 idle minutes at the prompt. The default umask is 027.
The SSH server on gayming disallows TCP forwarding. SSH stays off on rwslaptop.

Git checks transferred objects and preserves symlinks. The kernel module
restrictions cover CIFS and virtio-9p, so kernel SMB and 9p mounts may fail.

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

### AppArmor profiles

Both NixOS hosts load [apparmor.d](https://github.com/roddhjav/apparmor.d)
through the `security-nix` flake input. [Its module](https://github.com/Yunor743/security.nix/blob/main/modules/apparmor.nix)
and [package](https://github.com/Yunor743/security.nix/tree/main/packages/apparmor-d)
are used unchanged. Host settings are in
[apparmor.nix](../../modules/config/security/apparmor.nix), and
[the upstream guide](https://github.com/Yunor743/security.nix/blob/main/docs/apparmor.md)
explains every option.

About 1,600 profiles start in complain mode, which logs instead of blocking.
**Explicit deny rules in a profile still block access.** The first boot
compiles every profile and takes a few minutes longer. Later boots use the
cache in `/var/cache/apparmor-d`, which gayming keeps between boots.

Run `sudo aa-status` to list the profiles and `aa-log` to read what they would
block. Enforce one profile at a time, after its log stays clean during normal
use:

```nix
security.apparmor-d.profiles = {
  top = "enforce";
  hyprland = "disable";
};
```

Add missing rules with `security.apparmor-d.localOverrides.<profile>`. If an
enforced profile breaks the login or the boot, start the previous generation.

`nix flake update security-nix` updates the module, the package and the
profiles together. Review the change first, because this code runs as root.

## Checking the running system

Run `sudo -v` followed by `just security-report` in the same terminal.
The report uses cached sudo credentials for read-only audit and AppArmor
queries. Keep the report itself under your own account so the secrets check
reflects your access. A skipped check means the result is unknown.

A live switch leaves locked audit rules in place. After changes to the rules
or backlog, use `just boot <host>` and reboot to load them. This also applies
if a previous live switch left `audit-rules-nixos.service` failed.

[auditing.nix](../../modules/config/security/auditing.nix) adds rules for the sops
key and the SSH keys, which the CIS rules do not cover. Find these events with
`sudo ausearch --start today --key sops-key --interpret`, or `--key ssh-access`.

After rebooting, check that the audit backlog limit is 8192. Lost records
count from boot, even when the current queue is empty. Compare two runs to
see whether losses are continuing. A larger queue can absorb bursts but
cannot recover lost events.

AppArmor can be active with zero policies. Complain profiles log violations,
while enforcing profiles can block them. Run `sudo aa-status` to see which
profiles and processes are covered. A positive count alone does not establish
coverage for a particular application.
