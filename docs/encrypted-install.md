# Clean installation profiles

Follow the [installation guide](../NIXOS_INSTALLATION.md) for both NixOS hosts.
Both use manual LUKS2 unlock and Btrfs. Only `gayming` resets root on boot.
The laptop keeps root and home across reboots.

## What survives reboots on gayming

[home.nix](../modules/hosts/gayming/_home.nix) keeps the XDG personal folders, Projects, nix-config,
certs, SSH, GnuPG, GNOME keyrings, Steam, Unity game data, Lutris, the Zen
personal profile, Chrome and Firefox. Other home paths are disposable.

- Steam's default library keeps installed games, Workshop content, userdata,
  shader caches and Proton prefixes. Games that save outside these paths
  need their own entry in the list.
- Browser profiles and keyrings keep cookies, site storage and session
  history. Sign in again after the fresh install. Sites can expire logins
  independently of browser session recovery.

## VM tests

Run these on a Linux KVM host from the repository root.

```sh
nix build --impure --no-link -L -f tests/encrypted-install.nix --argstr host gayming
nix build --impure --no-link -L -f tests/encrypted-install.nix --argstr host rwslaptop
```

Each test formats a disposable virtual disk and unlocks a minimal guest
twice. They check the login hash and each host's persistence policy.
Both verify tmpfs and active zram. The VMs use a disposable key file for
formatting. On hardware, Disko prompts for the passphrase interactively.

## Guide alignment and deliberate exceptions for gayming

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
  [hardening.nix](../modules/hosts/gayming/_hardening.nix) augments the existing kernel restrictions,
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
