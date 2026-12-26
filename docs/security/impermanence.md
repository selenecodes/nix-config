# Ephemeral root

An ephemeral root is a temporary root filesystem (`/`). Each boot starts with an empty root.
NixOS creates the system configuration again. The Nix store, home directories, and files in `/persist` stay on disk.

For a new installation, follow the [installation guide](../../NIXOS_INSTALLATION.md).
To keep existing data and settings, [move the host](#move-a-host-and-restore-its-state).

The installer sets up this layout on both NixOS hosts.
The `gayming` configuration already enables `myConfig.security.impermanence.enable`.
The build rejects this option on the old disk layout.

## Required filesystems

| Path | Filesystem | Function |
| --- | --- | --- |
| `/` | tmpfs with `mode=755` | The mode limits write access. The root can hold up to 8 GiB. |
| `/nix` | btrfs, ext4, or xfs | Stores the system and packages. |
| `/persist` | btrfs, ext4, or xfs with `neededForBoot = true` | Keeps the files in the [persistence module](../../modules/config/security/impermanence.nix). |
| `/home` | btrfs, ext4, or xfs with `neededForBoot = true` | Gives SOPS access to `~/.config/sops/age/keys.txt` during startup. |

Use tmpfs for the root. With tmpfs, the initial RAM disk needs no script to delete data at startup.

### Memory

The 8 GiB limit includes `/tmp` and `/root`.
If a program reports “No space left on device”, use `/var/tmp` for large temporary files.
This directory uses disk space. The system uses [compressed swap](../../modules/config/system/zram.nix) in RAM.
The system has no swap on disk.

### The password

At each boot, NixOS creates `/etc/shadow` from the password configuration.
NixOS reads the hash for `selene` from `/persist/passwords/selene`.
The build rejects a path outside `/persist`.
If the hash is incomplete, `nixos-rebuild` and `nixos-install` stop.
Do not set `NIXOS_NO_CHECK=1`. This setting bypasses the check.

A change with `passwd` lasts only until the next boot.
Use this procedure to change the password permanently.

1. Run the command below. Enter the new password carefully. `mkpasswd` asks for the password only once.

   ```bash
   nix run nixpkgs#mkpasswd -- -m yescrypt | sudo install -m 0600 /dev/stdin /persist/passwords/selene
   ```

2. Rebuild the system.
3. Before you log out, test the new password with `su - selene`.

## Identify files that a restart removes

Run this report before you enable the option. The report makes no changes.

```bash
./scripts/impermanence-report.sh | less
```

The report lists files on `/` that the host configuration does not keep.
It skips other filesystems, including USB drives, network shares, and container mounts.
Check each additional disk before you erase it.

For each file, decide whether to discard it, create it again with Nix, or keep it in `/persist`.
To keep a directory, add an entry like this one.

```nix
environment.persistence."/persist".directories = ["/var/lib/example"];
```

The system discards `/var/lib/logrotate.status` and the contents of `/root`.
These contents include caches, SSH host records, and trusted Nix settings.

Nix keeps directories that services declare with `StateDirectory`.
These directories include Basalt models, USBGuard data, and the file integrity database.
Nix cannot identify all units that packages supply. Run the report again after you add a service.

## Check startup files in the home directory

The separate home filesystem keeps data for browsers, Steam, 1Password, keyrings, and rootless Podman.
A restart removes malware that exists only on the temporary root.
Malware in the home directory can start again.

Run `just security-report` to list startup files outside Nix control.
Check these locations.

- Shell files such as `~/.zshrc` and `~/.profile`
- User services in `~/.config/systemd/user` and programs in `~/.config/autostart`
- Git hooks and `core.hooksPath` in each repository
- `~/.ssh/config`, `~/.ssh/authorized_keys`, and programs in `~/.local/bin`

## Move a host and restore its state

**WARNING. This procedure erases the target disk.** Move one host at a time.
Do not use `install.sh` for this procedure. The installer does not restore backups.

### Back up the old system

1. Run the report on the old system.
2. Add the paths that you want to keep to the persistence configuration.
3. Mount a separate disk at `/mnt/backup`. The filesystem must preserve file ownership and permissions.
4. Run these commands to stop Docker and copy the filesystems in `/tmp/mounts`.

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

5. Check the list for missing filesystems, including a separate `/home`.
6. Correct each error that starts with `FAILED:`.
7. Close all applications that can change files in your home directory.
8. Compare the home directories and check the key and password files.

   ```bash
   rsync -aAXHn --checksum --numeric-ids --out-format='DIFFERENT: %n' /home/ /mnt/backup/home/
   ls -l /mnt/backup/home/selene/.config/sops/age/keys.txt /mnt/backup/etc/shadow
   ```

The first command must give no output. The second must show both files.
**Stop if you cannot read the backup or if files differ.**

### Prepare the new disk

1. Have the age recovery key available.
2. Boot from the NixOS installer USB drive.
3. Identify the target disk with `ls -l /dev/disk/by-id`.
4. Open a clone of this repository.
5. Replace `<disk>` with the disk identifier.

   **WARNING. The next command erases the disk after confirmation.**

6. Run disko. Check the disk identifier before you confirm. Enter a new LUKS passphrase when disko asks for it.

   ```bash
   sudo nix --extra-experimental-features 'nix-command flakes' run nixpkgs#disko -- \
     --mode destroy,format,mount --argstr device /dev/disk/by-id/<disk> lib/disks/ephemeral-root.nix
   ```

7. Check the encryption settings.

   ```bash
   sudo cryptsetup luksDump /dev/disk/by-partlabel/disk-main-root
   ```

The output must include `aes-xts-plain64`, `512 bits`, and `argon2id`.
The usual `Memory` value is `2097152` (2 GiB).
A slow computer or an installer with less than 4 GiB of RAM can give a lower value.

### Restore the files and install NixOS

1. Mount the backup at `/backup`.
2. Open a root shell in the same clone.
3. Replace `<host>` with `gayming` or `rwslaptop` in the commands below.
4. Restore the home directories and the files in the host persistence list.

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

5. Restore the password hash.

   ```bash
   install -d -m 0700 /mnt/persist/passwords
   grep '^selene:' /backup/etc/shadow | cut -d: -f2 | install -m 0600 /dev/stdin /mnt/persist/passwords/selene
   ```

6. Copy the repository to `/mnt/persist/etc/nixos/nix-config`. During installation, `/mnt/etc` is on the temporary root.
7. Open the host file `hardware-configuration.nix` in the copy.
8. Remove the old `fileSystems` entries.
9. If the configuration specifies an old LUKS device, remove that entry.
10. Add `../../../lib/disks/ephemeral-root-mounts.nix` to `imports`.
11. Set `myConfig.security.impermanence.enable = true`.
12. Install NixOS.

    ```bash
    nixos-install --flake /mnt/persist/etc/nixos/nix-config#<host> --no-root-passwd
    ```

13. Wait for `installation finished!`. If installation fails, correct the error. Repeat the installation command without formatting the disk.
14. Restart the computer.
15. Log in.
16. Check Wi-Fi and Bluetooth.
17. Check the results of `tailscale status`, `docker volume ls`, and `ls /run/secrets`.
18. Restart the computer again.
19. Repeat the login and service checks.
20. Keep the backup for several weeks.

## Unlock with both YubiKeys

Start after the first successful boot. Keep the disk passphrase available until all tests succeed.
Keep PINs, passphrases, and recovery keys out of this repository.

### Register the keys

1. Create a disk recovery key.

   ```bash
   disk=/dev/disk/by-partlabel/disk-main-root
   sudo systemd-cryptenroll --recovery-key "$disk"
   ```

2. Write the recovery key on paper.
3. Store the paper away from the computer.
4. Connect one YubiKey.
5. Check the FIDO2 PIN status with `ykman fido info`.
6. If necessary, set a PIN with `ykman fido access change-pin`.
7. Register the connected YubiKey.

   ```bash
   sudo systemd-cryptenroll --fido2-device=auto --fido2-with-client-pin=yes \
     --fido2-with-user-presence=yes "$disk"
   ```

8. Disconnect the first YubiKey.
9. Repeat steps 4 through 7 with the second YubiKey.
10. Run `sudo systemd-cryptenroll "$disk"`. Check for one `password` entry, one `recovery` entry, and two `fido2` entries.
11. Add this setting next to the disk layout import.

    ```nix
    boot.initrd.luks.devices.cryptroot.crypttabExtraOpts = ["fido2-device=auto"];
    ```

12. Run `just boot <host>` with the name of this host.

### Test each method

1. Restart with only the first YubiKey connected.
2. Restart with only the second YubiKey connected.
3. Disconnect both YubiKeys.
4. Restart the computer. Wait 30 seconds for the prompt.
5. Unlock the disk with the passphrase.
6. Restart without a YubiKey.
7. Unlock the disk with the recovery key.

### Back up the LUKS header

The disk requires its LUKS header for access.
Mount a separate backup disk at `/mnt/backup`.
After the restart, set `disk=/dev/disk/by-partlabel/disk-main-root` again.
Save the header on the backup disk.

```bash
sudo cryptsetup luksHeaderBackup "$disk" --header-backup-file /mnt/backup/luks-header.img
```

Remove the passphrase only if all four methods work and you no longer need the passphrase.

## Roll back

### Files are missing after a restart

1. Add each missing path to the persistence configuration.
2. Restore the files from the backup to the corresponding paths under `/persist`.
3. Rebuild the system.

### The system does not start

Select an earlier generation in the boot menu.
Only generations that use the new disk layout are available after the move.

### Login fails

1. Boot from the installer drive.
2. Unlock the disk with `cryptsetup open`.
3. Mount the `@persist` subvolume.
4. Write a new password hash to `passwords/selene` on that subvolume.
5. Restart the computer.

### Return to a permanent root

Install NixOS with a different disk layout.
If you only disable the option, the root filesystem still uses tmpfs.

## NixOS-Anywhere

[NixOS-Anywhere](https://github.com/nix-community/nixos-anywhere) can install NixOS over SSH.
**WARNING. The disko procedure erases the target disk.**
Both local hosts use the USB installer.
A remote installation requires the disko module and the disk definition in the host configuration.
Use `--extra-files` for the age key and password hash.

## Tests

Run `just test` to check the assertions, persistence list, TRIM, and swap in `tests/security-impermanence.nix`.
Use KVM to reduce the time for these two virtual machine tests.

```bash
# Reboots a machine and checks what stays, what goes and what the report says.
nix build -L .#legacyPackages.x86_64-linux.vm-test-impermanence
# Formats an empty disk, installs on it, boots from it and replaces a lost password.
nix build -L .#legacyPackages.x86_64-linux.vm-test-impermanence-install
```

Test YubiKey access and backup restoration separately on a physical host.
