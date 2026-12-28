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

Both NixOS hosts use two sets of profiles. Obsidian and Slack have local
policies. Signal and the system tools use [apparmor.d](https://github.com/roddhjav/apparmor.d/tree/4c4fec70fcd19307a871b3ecc7f117a9ad989c9f),
the collection packaged by [security.nix](https://github.com/Yunor743/security.nix/tree/b8aaaa877a52d084df2328303c4a4a369dab86fe/packages/apparmor-d).
We pin the collection and Go dependencies directly. Our build runs the
upstream preprocessor with Nix store paths, expands includes for selected
profiles and checks them with the same parser configuration as the host.
Only selected profiles load. A missing or incompatible selection fails the build.

#### System tools

`findmnt`, `lsblk` and `top` start in complain mode. **Explicit deny rules
still block access**, including the network denials in the lsblk profile.
Check `sudo aa-status` and `journalctl -k --grep=apparmor` before enforcing
a profile. To confirm that a program actually attaches, run `top` and check
`cat /proc/$(pgrep -n -x top)/attr/current` in another terminal.

Use the filename in the upstream collection. For example, to try acpi and
remove the findmnt profile, add these settings to the host configuration.

```nix
myConfig.security.apparmor.profiles = {
  acpi = "complain";
  findmnt = "disable";
};
```

Set a profile to `"enforce"` only after testing. The local package adapts
common executable and library paths. Additional profiles may need NixOS
rules for wrappers, helpers or persistent directories. Test them one at a
time.

#### Signal

The Linux package keeps the executable produced by Signal's electron-builder
step. The command `signal-desktop` links to `lib/signal-desktop/signal-desktop`
in its own Nix store path. This lets the upstream profile attach without
confining other Electron apps. The package still uses the pinned nixpkgs
Electron runtime and Signal sources. The override can require a local build.
The macOS package stays unchanged.

Signal starts in complain mode. Its upstream profile replaces the local
private-path rules. The Chrome sandbox and link opener profiles follow
`myConfig.security.apparmor.profiles.signal-desktop`. The link opener rule
takes precedence over the generic rule for gio.

Quit and reopen Signal after switching. Check the running profile with
`cat /proc/$(pgrep -o -x signal-desktop)/attr/current`. Expect
`signal-desktop (complain)`. Check links, attachments, calls, screen sharing
and keyring access before changing the mode to `"enforce"`.

#### Local desktop profiles

Obsidian and Slack start in complain mode. Save your work and quit
these apps before switching generations. CIS can stop running processes when
a new profile applies to them. Restart each app and check its access with
`journalctl -k --grep=apparmor`. To block the private paths in the Slack
profile, set `myConfig.security.apparmor.enforce = ["slack"];`.
To remove both sets of profiles while keeping CIS AppArmor enabled, set
`myConfig.security.apparmor.enable = false;`.
