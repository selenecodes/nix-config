# Secure Boot and disk unlock

Everything on this page is off by default. Each part needs a step that only you can do at the computer.

| Option | What it does | Hosts |
| --- | --- | --- |
| `myConfig.security.secureBoot.enable` | Signs the boot files with your own key | Both, but see [gayming](#gayming-is-not-encrypted) |
| `myConfig.security.fido2Unlock.enable` | Unlocks the disk with a YubiKey | `rwslaptop` |
| `myConfig.security.tpm2.enable` | Adds tools to read the TPM | Both |

Set options in `modules/hosts/<host>/default.nix`. `rwslaptop` lives in `work-laptop`.

Secure Boot stops someone from changing the boot files to steal your passphrase. It does not encrypt
anything, and it does not protect a computer that is already running. Ask your IT department before you
change the firmware of `rwslaptop`.

## Before you start

1. Make a NixOS installer USB stick. You need it if the computer does not boot.
2. If Windows is also installed, save its BitLocker recovery key. Changing Secure Boot makes Windows ask for it.
3. On `rwslaptop`, find the encrypted disk and make two backups:

   ```bash
   sudo cryptsetup status cryptroot | grep device:   # For example /dev/nvme0n1p2
   disk=/dev/nvme0n1p2                               # Use your own
   sudo systemd-cryptenroll --recovery-key "$disk"
   sudo cryptsetup luksHeaderBackup "$disk" --header-backup-file luks-header.img
   ```

   Write the recovery key down and keep it away from the laptop. Move `luks-header.img` to an encrypted
   place that is not the laptop. Anyone with that file and a passphrase that worked when you made it can
   open the disk.

## Turn on Secure Boot

Keep Secure Boot off in the firmware until step 7.

1. Check the space on `/boot`. Old and new files exist side by side during the first rebuild, so `Avail` must
   be larger than what `EFI/nixos` uses now. If it is not, remove old versions with
   `nh clean all --keep 1` and rebuild first.

   ```bash
   df -h /boot
   sudo du -sh /boot/EFI/nixos
   ```

2. Make the keys. They go to `/var/lib/sbctl`. Never copy them into this repository.

   ```bash
   sudo nix run nixpkgs#sbctl -- create-keys
   ```

3. Set `myConfig.security.secureBoot.enable = true;` and run `just boot <host>`. Without keys, this step fails
   and the old boot files stay in place.
4. Check the signatures:

   ```bash
   sudo sbctl verify
   ```

   `EFI/BOOT/BOOTX64.EFI`, `EFI/systemd/systemd-bootx64.efi` and every file in `EFI/Linux` must be signed.
   Files in `EFI/nixos` are **not** signed. That is fine: the signed files contain their checksums.
   `memtest.efi` is not signed either. Do not go on if another file is unsigned.
5. Reboot, with Secure Boot still off. Check that the system starts as usual.
6. Run `systemctl reboot --firmware-setup`. In the Secure Boot menu, choose "Reset to Setup Mode" or delete only
   the Platform Key (PK). Do not clear all keys, because that also removes the list of banned boot files
   (dbx). Boot NixOS and add your keys:

   ```bash
   sudo sbctl status                      # Must say that Setup Mode is enabled
   sudo sbctl enroll-keys --microsoft     # gayming
   sudo sbctl enroll-keys --microsoft --firmware-builtin   # rwslaptop
   ```

   **Never leave out `--microsoft`.** The graphics card and other devices have firmware that Microsoft signed.
   Without its keys the screen can stay black, and some computers do not start at all.
   `--firmware-builtin` also keeps the keys of the laptop's maker, which firmware updates can need.
7. Reboot. If the firmware did not turn Secure Boot on by itself, turn it on in the firmware menu.
8. Run `bootctl status`. It must say `Secure Boot: enabled (user)`. Run `nvidia-smi` as well.
9. Set a firmware password. Without one, anyone at the computer can turn Secure Boot off again.
10. Remove the old menu entries. They point to unsigned or deleted files and no longer start:

    ```bash
    sudo sh -c 'rm -f /boot/loader/entries/nixos-*.conf /boot/loader/entries/memtest86.conf'
    ```

Every later rebuild signs its files automatically.

### What changes

- **Memtest86+** on `gayming` is gone from the boot menu, because it is not signed. To use it, turn Secure Boot
  off in the firmware and start it from a USB stick.
- **The boot menu** no longer lets you edit the kernel command line. `configurationLimit` still applies.
- **NVIDIA** keeps working. Secure Boot does not turn on kernel lockdown here, and our kernels do not require
  signed modules. This also means that root can still load any module. See
  [kernel.nix](../../modules/config/security/kernel.nix) for why lockdown is off.
- **Windows** keeps starting, because `--microsoft` includes its keys. Do not let another Linux system use the
  `EFI/nixos` folder: Lanzaboote deletes files there that it does not know.
- **USB sticks** with the NixOS installer only start after you turn Secure Boot off.

### If it does not start

Turn Secure Boot off in the firmware. The signed files also start without it. You can then pick an older
version in the boot menu as usual. If there is no picture at all, connect the screen to the motherboard, or
reset the firmware settings (see the motherboard manual).

### Turn it off again

1. Turn Secure Boot off in the firmware **first**.
2. Remove the option and run `just boot <host>`.
3. Remove the old signed entries: `sudo sh -c 'rm -f /boot/EFI/Linux/nixos-*.efi'`.
4. Optional: restore the factory keys in the firmware menu.

## Unlock the disk with a YubiKey

This is for `rwslaptop`. Your passphrase keeps working. Do "Before you start" first.

1. Set a FIDO2 PIN if the YubiKey has none. Check with `ykman fido info`, set one with
   `ykman fido access change-pin`.
2. Add the YubiKey, then your backup YubiKey. Plug in **one at a time** and run this for each:

   ```bash
   sudo systemd-cryptenroll --fido2-device=auto "$disk"
   ```

3. Run `sudo systemd-cryptenroll "$disk"`. It must list `password`, `recovery` and one `fido2` line per YubiKey.
4. Set `myConfig.security.fido2Unlock.enable = true;` and run `just boot rwslaptop`.
5. Reboot with the YubiKey plugged into the laptop itself, not the dock. Enter its PIN and touch it.
6. Reboot once **without** the YubiKey. After 30 seconds you get the normal passphrase question. Check that the
   passphrase works. Do not remove it.

If you lose a YubiKey, find its slot with `sudo systemd-cryptenroll "$disk"` and remove only that slot with
`sudo systemd-cryptenroll --wipe-slot=<number> "$disk"`.

To go back, remove the option and rebuild. `sudo systemd-cryptenroll --wipe-slot=fido2 "$disk"` removes all
YubiKeys from the disk. The old header backup still accepts them, so replace it.

## TPM

The TPM is a chip that records what started. Each kind of record has a number, called a PCR. PCR 7 holds the
Secure Boot state and keys, and PCR 4 holds the boot files.

`myConfig.security.tpm2.enable` adds tools to look at this. It changes nothing about how the disk unlocks.

```bash
systemd-analyze pcrs                                                      # Current values
sudo tpm2_eventlog /sys/kernel/security/tpm0/binary_bios_measurements     # What was recorded
```

The TPM can also hold a disk key and release it only if the PCRs match. We do not offer an option for that:

- With the TPM alone, a stolen laptop unlocks its own disk. A YubiKey does not have this problem.
- PCR 7 means nothing while Secure Boot is off. Any USB stick then gives the same value.
- PCR 7 stays the same after a NixOS update, which is handy. But it changes when you change the Secure Boot
  keys or a firmware update changes the list of banned files. You then need the passphrase and have to add the
  TPM again.
- PCR 7 only says that your key signed the boot files, not which version they are. An old, vulnerable version
  is accepted too.
- PCR 4 is stricter, but changes with every update. Lanzaboote can handle that, but the systemd part it uses is
  still experimental.

If you ever use the TPM, add a PIN (`--tpm2-with-pin=yes`) and keep the passphrase and recovery key.

## gayming is not encrypted

The disk of `gayming` is not encrypted. Someone who can reach the disk can read everything, including the
Secure Boot keys, and can change the system without touching the boot files. Secure Boot adds little until
that is fixed, so a rebuild with it on prints a warning. The YubiKey option refuses to build.

The way to encrypt it is a reinstall with [`install.sh`](../../NIXOS_INSTALLATION.md), which sets up LUKS2.
**That erases the whole disk.** Back up at least your home folder, the age key and the container data first.
Basalt downloads its model again. After that you type a passphrase at every boot, so the computer can no longer
start by itself after a power cut or when you wake it from off over the network. Remote access works only
after someone unlocks it. Commit the new `hardware-configuration.nix`. Then all options on this page work there too.

Sources: [Lanzaboote](https://github.com/nix-community/lanzaboote/tree/v1.2.0/docs),
[sbctl](https://github.com/Foxboron/sbctl/wiki/FAQ),
[systemd-cryptenroll](https://www.freedesktop.org/software/systemd/man/latest/systemd-cryptenroll.html),
[PCR list](https://uapi-group.org/specifications/specs/linux_tpm_pcr_registry/).
