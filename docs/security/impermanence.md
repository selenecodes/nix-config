# Ephemeral root

With `myConfig.security.impermanence.enable`, `/` is a tmpfs that is empty after every boot. Only
the state listed in [`impermanence.nix`](../../modules/config/security/impermanence.nix) stays,
because it lives on `/persist`. Malware that hides in `/etc` or `/var` outside that list does not
survive a reboot, and you find out which state a host really has.

It is **off on every host and cannot be enabled on the current disks**. `gayming` and `rwslaptop`
have one ext4 filesystem for everything. Moving means a backup, an erased disk and a new
installation. The build refuses the option until the new layout is in place.

## What it needs

| Path | Filesystem | Why |
| --- | --- | --- |
| `/` | tmpfs with `mode=755` | Empty after a boot. Without the mode, every user can write to it. |
| `/nix` | btrfs, ext4 or xfs | The system itself. |
| `/persist` | the same, with `neededForBoot = true` | The kept state. |
| `/home` | the same, with `neededForBoot = true` | sops reads `~/.config/sops/age/keys.txt` early in the boot. |

Only a tmpfs root is supported. A btrfs root that is rolled back at boot needs a script that
deletes data in the initrd, and a mistake there is worse than using some memory.

### The password

No host declares a password. It only exists in `/etc/shadow`, which is gone after a reboot, so
**nobody could log in**. The option therefore reads the hash from `/persist/passwords/selene`:

- The build fails if the file is configured outside `/persist`.
- `nixos-rebuild` and `nixos-install` stop if the file has no hash in it.
- `passwd` no longer changes the password. Write a new hash to the file and rebuild:

  ```bash
  nix run nixpkgs#mkpasswd -- -m yescrypt | sudo install -m 0600 /dev/stdin /persist/passwords/selene
  ```

  `mkpasswd` asks only once, so a typing mistake is easy. After the rebuild, try the new password
  with `su - selene` in a terminal before you log out.

## See what would be lost

This only reads. It works today, while the option is off:

```bash
./scripts/impermanence-report.sh | less
```

It lists every file on `/` that the list for this host does not cover. Decide for each one: forget
it, declare it in Nix, or keep it:

```nix
environment.persistence."/persist".directories = ["/var/lib/example"];
```

Known and accepted: `/root` (caches, SSH known hosts, trusted Nix settings) and
`/var/lib/logrotate.status`. State folders that a service declares with `StateDirectory` are kept
automatically. That covers Basalt's models, USBGuard and the file integrity database. Units that come from a package are not visible to Nix, so check the report again
after you add a service.

## The home folder

Keep the whole home on its own filesystem first. That is what the layout does, and nothing in it
gets lost. Listing single files per user is a later step, if ever: browsers, Steam, 1Password,
keyrings and rootless Podman all keep state there, and a forgotten folder is lost at the next boot.

It also means that an ephemeral root **does not clean the home**. These can start malware again
after a reboot:

- shell files, such as `~/.zshrc` and `~/.profile`
- user services in `~/.config/systemd/user` and programs in `~/.config/autostart`
- Git hooks and `core.hooksPath`, also inside each repository
- `~/.ssh/config`, `~/.ssh/authorized_keys` and programs in `~/.local/bin`

`just security-report` lists the startup files that Nix does not manage.

## Move a host

Do one host at a time. **This erases the disk.** `install.sh` does not know this layout, so do not
use it here.

1. On the old system, run the report and add what you want to keep.
2. Back up to another disk that keeps owners and permissions. Stop Docker first:

   ```bash
   sudo systemctl stop docker.socket docker
   sudo nix run nixpkgs#rsync -- -aAXH --numeric-ids --one-file-system --exclude=/nix / /mnt/backup/
   ```

   Check that you can read the backup, and that it has `home/selene/.config/sops/age/keys.txt`.
   Keep the recovery age key and a USB with the NixOS installer at hand.
3. Boot the installer and find the disk with `ls -l /dev/disk/by-id`. Then, in a clone of this
   repository:

   ```bash
   sudo nix --extra-experimental-features 'nix-command flakes' run nixpkgs#disko -- \
     --mode destroy,format,mount --argstr device /dev/disk/by-id/<disk> lib/disks/ephemeral-root.nix
   ```

   disko shows the disk, asks for confirmation and asks for a new LUKS passphrase.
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
   Replace the filesystems and LUKS device in the host's `hardware-configuration.nix` with the
   output of `nixos-generate-config --root /mnt --show-hardware-config`. Then:
   - give `/` the option `mode=755`
   - set `neededForBoot = true` for `/persist` and `/home`
   - set `myConfig.security.impermanence.enable = true` for this host
7. Install and reboot:

   ```bash
   nixos-install --flake /mnt/persist/etc/nixos/nix-config#<host> --no-root-passwd
   ```

8. Log in, then check Wi-Fi, Bluetooth, `tailscale status`, `docker volume ls` and
   `ls /run/secrets`. Reboot and check again. Keep the backup for a few weeks.

## Roll back

- **Something is missing after a reboot:** add its path to the list, copy it to `/persist` and
  rebuild. Files that were only on `/` are gone; take them from the backup.
- **The new system does not boot:** choose an older generation in the boot menu. Each one with this
  option has the same disks. Generations from before the move are not on the new disk.
- **Cannot log in:** boot the installer, unlock the disk with `cryptsetup open`, mount the
  `@persist` subvolume and write a new hash to `passwords/selene`. It is read at every boot.
- **Stop using it:** the option cannot simply be turned off, because `/` stays a tmpfs until the disk
  has a normal root. Reinstall with `install.sh` and restore the backup.

## NixOS-Anywhere

[NixOS-Anywhere](https://github.com/nix-community/nixos-anywhere) installs over SSH and can format
the disk with disko. It is not set up here: it needs the disko module and the disk in the host
configuration, and both hosts are within reach of a USB stick. It also **erases the target**, and the
age key and password hash would have to go along with `--extra-files`. Consider it only for a new or
remote machine.

## Tests

`tests/security-impermanence.nix` checks the assertions and the list, and runs with `just test`.
This one boots a virtual machine twice. It checks what stays, what goes and what the report says,
and formats an empty virtual disk with the layout. It needs KVM to be quick:

```bash
nix build -L .#legacyPackages.x86_64-linux.vm-test-impermanence
```
