# Ephemeral root

An ephemeral root starts with an empty root filesystem (`/`) at every boot.
NixOS recreates its configuration from Nix. Your home, the Nix store, and
files saved under `/persist` stay on disk. The
[persistence module](../../modules/config/security/impermanence.nix) controls
which files from places such as `/etc` and `/var` to keep. A reboot clears
files outside these locations, including malware stored only on the root.

The option is `myConfig.security.impermanence.enable`. The checked-in
`gayming` hardware configuration enables it. The installer sets up the new
layout on either NixOS host. If your computer still uses the old disk layout,
back up your files and reinstall. The build checks the layout before it lets
you enable the option.

## Required filesystems

| Path | Filesystem | Why |
| --- | --- | --- |
| `/` | tmpfs with `mode=755` | Starts empty at boot. The mode restricts who can write to it. The layout caps it at 8 GiB. |
| `/nix` | btrfs, ext4 or xfs | Stores the system and packages. |
| `/persist` | the same, with `neededForBoot = true` | Stores files you choose to keep. |
| `/home` | the same, with `neededForBoot = true` | sops reads `~/.config/sops/age/keys.txt` early in the boot. |

Use tmpfs for the root. This clears it at boot without an early startup script
that deletes data from a Btrfs root.

### Memory

`/` holds at most 8 GiB, including `/tmp` and `/root`. A program that needs more there gets "No space
left on device": let it use `/var/tmp`, which is on the disk. Files that nobody reads can move to the
[compressed swap](../../modules/config/system/zram.nix), which also lives in RAM. There is no swap on
a disk, so nothing from `/` or from memory ends up there.

### The password

NixOS needs to recreate `/etc/shadow` at boot so you can log in.
It reads the password hash for `selene` from `/persist/passwords/selene`.

- The build fails if the file is configured outside `/persist`.
- `nixos-rebuild` and `nixos-install` stop if the file has no complete hash in it. Setting
  `NIXOS_NO_CHECK=1` skips that check, so do not use it here.
- `passwd` no longer changes the password. Write a new hash to the file and rebuild:

  ```bash
  nix run nixpkgs#mkpasswd -- -m yescrypt | sudo install -m 0600 /dev/stdin /persist/passwords/selene
  ```

  `mkpasswd` asks only once, so a typing mistake is easy. After the rebuild, try the new password
  with `su - selene` in a terminal before you log out.

## See what a reboot would remove

Run this read-only report to check which files you would lose. You can run
it before you enable the option:

```bash
./scripts/impermanence-report.sh | less
```

It lists every file on `/` that the list for this host does not cover. It skips other filesystems,
such as a USB disk, a network share or the files of a running container. Check separate disks yourself before erasing them. For each file in the
report, decide whether to discard it, recreate it through Nix, or save it
under `/persist`. To keep a directory, add an entry like this:

```nix
environment.persistence."/persist".directories = ["/var/lib/example"];
```

The current setup discards `/root`, including its caches, SSH known hosts,
and trusted Nix settings, and `/var/lib/logrotate.status`. State folders that a service declares with `StateDirectory` are kept
automatically. That covers Basalt's models, USBGuard and the file integrity database. Units that come from a package are not visible to Nix, so check the report again
after you add a service.

## The home folder

The layout keeps the whole home directory on its own filesystem. This
preserves data from browsers, Steam, 1Password, keyrings, and rootless
Podman without having to list each location.

Because the home directory survives a reboot, software can start again from
any of these locations, including unwanted software:

- shell files, such as `~/.zshrc` and `~/.profile`
- user services in `~/.config/systemd/user` and programs in `~/.config/autostart`
- Git hooks and `core.hooksPath`, also inside each repository
- `~/.ssh/config`, `~/.ssh/authorized_keys` and programs in `~/.local/bin`

`just security-report` lists the startup files that Nix does not manage.

## Install from scratch

To wipe a computer and start clean, follow the [installation guide](../../NIXOS_INSTALLATION.md). The steps below
are for keeping your files and settings.

## Move a host and restore its state

**This procedure erases the disk.** Move one host at a time. Use the steps
below to restore the backup as part of the move.

1. On the old system, run the report and add what you want to keep.
2. Back up to another disk that keeps owners and permissions, mounted on `/mnt/backup`. Stop Docker
   first. This copies **every** disk filesystem, also a `/home` of its own. Check the list that it
   prints: a filesystem that is not on it is not in the backup.

   ```bash
   sudo systemctl stop docker.socket docker
   sudo -i
   nix shell nixpkgs#rsync
   set -o pipefail
   findmnt -rnv -o TARGET -t ext4,btrfs,xfs,vfat | sort -u | grep -vE '^/(nix|mnt|media|run)(/|$)' > /tmp/mounts
   cat /tmp/mounts
   while read -r mount; do
     mkdir -p "/mnt/backup$mount"
     rsync -aAXH --numeric-ids --one-file-system --exclude=/nix/ --exclude=/mnt/ "${mount%/}/" "/mnt/backup${mount%/}/" || echo "FAILED: $mount"
   done < /tmp/mounts
   ```

   Then check the backup. The first command compares the contents of all your files, which takes a
   while, and must print nothing. Close your programs first, or it lists files that just changed:

   ```bash
   rsync -aAXHn --checksum --numeric-ids --out-format='DIFFERENT: %n' /home/ /mnt/backup/home/
   ls -l /mnt/backup/home/selene/.config/sops/age/keys.txt /mnt/backup/etc/shadow
   ```

   Keep the recovery age key and a USB with the NixOS installer at hand. **Do not continue without a
   backup you can read.** The next step cannot be undone.
3. Boot the installer and find the disk with `ls -l /dev/disk/by-id`. Then, in a clone of this
   repository:

   ```bash
   sudo nix --extra-experimental-features 'nix-command flakes' run nixpkgs#disko -- \
     --mode destroy,format,mount --argstr device /dev/disk/by-id/<disk> lib/disks/ephemeral-root.nix
   ```

   disko shows the disk, asks for confirmation and asks for a new LUKS passphrase. Check the result:

   ```bash
   sudo cryptsetup luksDump /dev/disk/by-partlabel/disk-main-root
   ```

   It must say `aes-xts-plain64`, `512 bits` and `argon2id`. `Memory` should be `2097152`, which is
   2 GiB. It is lower if the installer has less than 4 GiB of RAM or the computer is slow.
4. Mount the backup on `/backup` and copy the kept state. Run this as root in the same clone, with
   the right host:

   ```bash
   rsync -aAXH --numeric-ids /backup/home/ /mnt/home/
   nix --extra-experimental-features 'nix-command flakes' eval --raw \
     .#nixosConfigurations.<host>.config.myConfig.security.impermanence.keptPaths \
     --apply 'builtins.concatStringsSep "\n"' > /tmp/kept
   echo >> /tmp/kept
   grep -vE '^/(boot|home|nix|persist|var/tmp)$' /tmp/kept | while read -r path; do
     if [ -e "/backup$path" ]; then (cd /backup && rsync -aAXHR --numeric-ids ".$path" /mnt/persist/); fi
   done
   ```

5. Keep the current password:

   ```bash
   install -d -m 0700 /mnt/persist/passwords
   grep '^selene:' /backup/etc/shadow | cut -d: -f2 | install -m 0600 /dev/stdin /mnt/persist/passwords/selene
   ```

6. Put the clone in `/mnt/persist/etc/nixos/nix-config`. Not in `/mnt/etc`, which is a tmpfs now.
   In the host's `hardware-configuration.nix`:
   - remove everything under `fileSystems`, and the old LUKS device if there is one
   - add `imports = [../../../lib/disks/ephemeral-root-mounts.nix];`, which mounts the new layout
   - set `myConfig.security.impermanence.enable = true`
7. Install and reboot:

   ```bash
   nixos-install --flake /mnt/persist/etc/nixos/nix-config#<host> --no-root-passwd
   ```

   Wait for `installation finished!` before you reboot. If it stops early, fix
   the cause and rerun the install command without formatting again.
8. Log in, then check Wi-Fi, Bluetooth, `tailscale status`, `docker volume ls` and
   `ls /run/secrets`. Reboot and check again. Keep the backup for a few weeks.

## Unlock with both YubiKeys

After you boot successfully, set up each YubiKey as a separate way to unlock
the disk. Keep your passphrase available while you test.

1. Make a recovery key. Write it on paper and keep it away from the computer:

   ```bash
   disk=/dev/disk/by-partlabel/disk-main-root
   sudo systemd-cryptenroll --recovery-key "$disk"
   ```

2. Each YubiKey needs a FIDO2 PIN. Check with `ykman fido info`, set one with
   `ykman fido access change-pin`.
3. Plug in **one YubiKey at a time** and run this for each of them:

   ```bash
   sudo systemd-cryptenroll --fido2-device=auto --fido2-with-client-pin=yes \
     --fido2-with-user-presence=yes "$disk"
   ```

4. `sudo systemd-cryptenroll "$disk"` must now list `password`, `recovery` and two `fido2` lines.
5. Add this next to the import of the layout, then rebuild with `just boot <host>`:

   ```nix
   boot.initrd.luks.devices.cryptroot.crypttabExtraOpts = ["fido2-device=auto"];
   ```

6. Test every way in: reboot with the first YubiKey, with the second one, and with none. Without a
   YubiKey you get the normal question after 30 seconds. Try the passphrase there once and the
   recovery key once.
7. Save the header, because without it nothing opens the disk. Keep the file on a disk that is not in
   this computer:

   ```bash
   sudo cryptsetup luksHeaderBackup "$disk" --header-backup-file /mnt/backup/luks-header.img
   ```

Only remove the passphrase after all of step 6 worked, if you want to remove it at all. Never put a
PIN, passphrase or recovery key in this repository.

## Roll back

- **Something is missing after a reboot:** add its path to the list, copy it to `/persist` and
  rebuild. Files that were only on `/` are gone; take them from the backup.
- **The new system does not boot:** choose an older generation in the boot menu. Each one with this
  option has the same disks. Generations from before the move are not on the new disk.
- **Cannot log in:** boot the installer, unlock the disk with `cryptsetup open`, mount the
  `@persist` subvolume and write a new hash to `passwords/selene`. It is read at every boot.
- **Stop using it:** the option cannot simply be turned off, because `/` stays a tmpfs until the disk
  has a normal root. That means a new installation with another layout.

## NixOS-Anywhere

[NixOS-Anywhere](https://github.com/nix-community/nixos-anywhere) installs over SSH and can format
the disk with disko. It is not set up here: it needs the disko module and the disk in the host
configuration, and both hosts are within reach of a USB stick. It also **erases the target**, and the
age key and password hash would have to go along with `--extra-files`. Consider it only for a new or
remote machine.

## Tests

`tests/security-impermanence.nix` checks the assertions, the list, TRIM and the swap, and runs with
`just test`. Two more tests start virtual machines and need KVM to be quick:

```bash
# Reboots a machine and checks what stays, what goes and what the report says.
nix build -L .#legacyPackages.x86_64-linux.vm-test-impermanence
# Formats an empty disk, installs on it, boots from it and replaces a lost password.
nix build -L .#legacyPackages.x86_64-linux.vm-test-impermanence-install
```

Use a real host to verify the YubiKey steps and a migration from backup.
The automated tests cover the configuration and VM scenarios above.
