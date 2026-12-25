# Fresh encrypted install for gayming

**This reset permanently removes every partition on the selected NVMe.**
Keep the gayming SOPS age identity on separate media before erasing the
drive. The reset discards the old home and does not sanitize remapped SSD
cells. Only the installer's staged copy replaces
`modules/hosts/gayming/hardware-configuration.nix`.

## What survives reboots after installation

[home.nix](home.nix) keeps the XDG personal folders, Projects, nix-config,
certs, SSH, GnuPG, GNOME keyrings, Steam, Unity game data, Lutris, the Zen
personal profile, Chrome and Firefox. Other home paths are disposable.

- Steam's default library keeps installed games, Workshop content, userdata,
  shader caches and Proton prefixes. Games that save outside these paths
  need their own entry in the list.
- Browser profiles and keyrings keep cookies, site storage and session
  history. Sign in again after the fresh install. Sites can expire logins
  independently of browser session recovery.

## Rehearse and install

Run `nix build --impure --no-link -L -f reset/test.nix` on a Linux KVM host.
This exercises the actual Disko layout on a blank virtual disk and boots a
minimal encrypted guest twice. It tests password recovery from the hash,
root and nested subvolume removal, selected home persistence, machine ID,
/etc/nixos, /var/lib and tmpfs. It does not run the destructive wrapper,
the full graphical installation, or real firmware and driver tests.

Boot current NixOS installation media in UEFI mode, with Secure Boot off
for the unsigned boot chain. Have Ethernet, reliable power and a trusted
Git checkout containing this work on separate media. A remote clone will
not include uncommitted work. Stay outside /mnt. Run as root from that
checkout. Use the live system's tools or add missing ones with
`nix shell nixpkgs#age nixpkgs#git nixpkgs#mkpasswd nixpkgs#cryptsetup`.

```sh
lsblk -o NAME,TYPE,SIZE,MODEL,SERIAL,FSTYPE,MOUNTPOINTS
ls -l /dev/disk/by-id/nvme-*
disk=/dev/disk/by-id/nvme-REPLACE_WITH_WHOLE_DRIVE_ID
key=/media/keys/gayming.age
bash reset/install.sh "$disk" "$key"
```

The default preflight evaluates the target, builds the formatter and prints
the selection. It does not partition. Check the serial against the physical
drive. After preflight, if you accept permanent data loss, run the same
command with `--erase` appended. Use a long random LUKS passphrase and
a different login password, both at least 16 characters. Prefer ASCII you
can reliably enter with the boot keyboard layout. The final prompt requires
`ERASE` followed by the displayed serial. Disko's wipe flag applies to
the one disk declared in [layout.nix](layout.nix).

The script requires an unmounted whole NVMe, empty /mnt, a matching age
identity and no conflicting labels. It stages credentials in tmpfs. The
full install needs network access and can still fail after formatting.
If interrupted after partitioning, **do not rerun the wipe**. Check the
mounts and recover the staged source in /run/gayming-source.* or the saved
copy under /mnt/persist/etc/nixos/nix-config. If already provisioned,
verify /mnt/persist/private contains both files before retrying only
`nixos-install --root /mnt --no-root-passwd --flake path:/run/gayming-source.REPLACE#gayming`.
Never put /persist/private inside a flake source.

Before rebooting, test the passphrase and save a header backup to a separate
secure mounted recovery volume. Confirm the correct device and mount first.

```sh
cryptsetup open --test-passphrase /dev/disk/by-partlabel/gayming-luks
mountpoint /media/recovery && cryptsetup luksHeaderBackup /dev/disk/by-partlabel/gayming-luks \
  --header-backup-file /media/recovery/gayming-new.luks
```

## After first boot

Verify console login, sudo, `nvidia-smi`, `findmnt /`, `findmnt /tmp`,
`systemctl --failed`, `aa-status`, `chronyc authdata`, `resolvectl status`
and `sudo auditctl -l`. Confirm a test file in Documents survives and
a loose test file under home vanishes on the next reboot.

The authoritative installed copy is /etc/nixos/nix-config (root-owned).
Use `sudo nixos-rebuild boot --flake path:/etc/nixos/nix-config#gayming`.
When resuming work in a Git clone, copy the installed hardware-configuration.nix
into it first. Rebuilding from the old ext4 definition breaks boot. Keep
the generated hardware file with the matching layout. Use
`sudo sh -c 'umask 077; mkpasswd -m yescrypt > /persist/private/selene.hash.new && mv /persist/private/selene.hash.new /persist/private/selene.hash'`
and reboot for password changes. With immutable accounts a plain passwd
change will not persist. Back up /persist/private separately.

## Guide alignment and deliberate exceptions

- [Encrypted installation](https://saylesss88.github.io/installation/enc/enc_install.html)
  and [impermanence](https://saylesss88.github.io/installation/enc/encrypted_impermanence.html).
  Disko creates a 2 GiB EFI partition and LUKS2 AES-256-XTS with Argon2id.
  Discards can reveal allocation patterns. A systemd initrd unit restores
  root from a read-only Btrfs snapshot. /nix, /var/lib, /var/log and
  /persist survive. This retains service databases and logs, including
  potentially hostile state. Only selected /etc paths persist. Home uses
  the requested allowlist instead of the guide's whole-home subvolume.
  Retain zram, disable hibernation, use tmpfs for /tmp and scrub weekly.
- [Host hardening](https://saylesss88.github.io/nix/hardening_NixOS.html).
  [hardening.nix](hardening.nix) augments the existing kernel restrictions,
  enables AppArmor and auditd, suppresses stored crash dumps, requires sudo
  authentication each time, and limits SSH to declared keys over Tailscale.
  Docker, Bifrost and Basalt are disabled. Restore them together only after
  reviewing service permissions and network exposure. Steam is still installed.
  AppArmor only confines programs with loaded profiles.
- [Networking](https://saylesss88.github.io/nix/hardening_networking.html)
  and [browser privacy](https://saylesss88.github.io/nix/browsing_security.html).
  Strict Quad9 DNS over TLS with DNSSEC, Chrony NTS, HTTPS-only and tracking
  protections for Zen's personal profile. Test local names, MagicDNS,
  captive portals and blocked TCP 853. No MAC rotation on the wired WoL
  interface. No assumption that all applications use the system resolver.
- [Secure Boot](https://saylesss88.github.io/installation/enc/lanzaboote.html)
  requires separate key enrollment and recovery testing. No firmware changes,
  module locking, mandatory signatures or lockdown until Zen and NVIDIA
  module trust is verified. No global allocator replacement, blanket
  nix-mineral defaults or automatic USBGuard deny rules. Inventory the
  keyboard, recovery devices and controllers first. These can break login,
  GPU drivers or sandboxing. [GPG key custody](https://saylesss88.github.io/nix/gpg-agent.html)
  and hardware token enrollment require individual keys and recovery plans.
- Manual LUKS unlock only. No Tang, TPM or network keyslot is installed.
  See [the hybrid Tang assessment](../docs/pqc-network-unlock.md).
