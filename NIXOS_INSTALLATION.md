# NixOS installation guide

**A clean install erases the whole target disk.** If you only need to update
a working system, run `just build <host>`.

Use this guide to install NixOS on `gayming` or `rwslaptop`. The installer
encrypts the disk with LUKS2 and sets up an
[ephemeral root](docs/security/impermanence.md). The root filesystem starts
empty at each boot. The system, your home directory, and files under
`/persist` stay on disk.

## 1. Before you start

**Save what you want to keep** on another disk or computer, and open the copies to check them:

- Documents, the Obsidian vault, and game saves that are not in the cloud.
- Repositories with changes that you did not push, including `~/nix-config`.
- SSH and GPG keys that are not in 1Password or on a YubiKey.
- Browser profiles that do not sync, and Signal. Without a transfer, its history is gone.

Gather the following before you reboot:

| What | Where to find it |
| --- | --- |
| Two USB sticks | One for the installer (4 GB or more), one for your keys. You will erase both. |
| Age key of this computer | `~/.config/sops/age/keys.txt` on this computer, or 1Password. Not the recovery key. |
| GitLab certificate | `~/certs/gitlab-at-rws-nl/git-rws-nl-mtls.pem`. Without it, GitLab at work and Bifrost do not work. |
| 1Password account | Your password **and** the Emergency Kit, on paper or on your phone. |
| Two-factor codes | Your phone or both YubiKeys, for GitHub, Azure and Tailscale. |
| Another computer or phone | To read this guide during the installation. |
| A disk passphrase and a login password | Choose them now, and save the passphrase in 1Password. |
| Only on `rwslaptop` | A browser download of [Citrix](#citrix-workspace) and [DisplayLink](#displaylink), after the installation. |

Remove this computer in the Tailscale admin console so the new installation can reuse its name.

## 2. Make the USB sticks

### Make the installer USB

Download the [NixOS minimal ISO](https://nixos.org/download) for x86_64 and compare its checksum with
the one on that page. Use `sha256sum <file>` on Linux or `shasum -a 256 <file>`
on macOS. **Writing the ISO erases the USB stick.** Check the device name
and size and replace the example device in the command with yours.

On Linux:

```bash
lsblk -o NAME,SIZE,MODEL,TRAN
sudo umount /dev/sdX*    # Only if it is mounted
sudo dd if=nixos-minimal.iso of=/dev/sdX bs=4M conv=fsync status=progress
```

On the Mac:

```bash
diskutil list external
diskutil unmountDisk /dev/diskN
sudo dd if=nixos-minimal.iso of=/dev/rdiskN bs=4m
```

### Copy your keys

Format the second stick as exFAT or FAT32. Put these files on it, not in a folder:

| File on the stick | Copy of |
| --- | --- |
| `gayming.txt` or `rwslaptop.txt` | The age key of that computer |
| `git-rws-nl-mtls.pem` | The GitLab certificate, with its private key |

These files are not encrypted, so keep the stick with you and erase it afterwards.

## 3. Start the installer

1. In the firmware settings, turn off **Secure Boot** and **Fast Boot**. The stick must start in UEFI mode.
2. Unplug external disks. Plug in the installer stick and choose it in the boot menu.
3. Connect the network cable, or run `nmtui` for Wi-Fi.
4. Plug in the stick with your keys, and run:

   ```bash
   nix-shell -p git --run "git clone https://github.com/selenecodes/nix-config.git"
   sudo bash nix-config/install.sh
   ```

## 4. Choose the disk and install

| Step | What you do |
| --- | --- |
| 1. Computer | Type `gayming` or `rwslaptop`. |
| 2. Keys | Choose the partition of the stick with your keys, such as `sdb1`. |
| 3. Password | Choose the password for logging in and `sudo`. |
| 4. Check | Wait for the installer to detect the hardware and check the configuration. |
| 5. Disk | Choose the disk, type its name again to **erase it**, and choose the disk passphrase. |
| 6. Install | Wait for the install to finish. If a download fails, the installer can retry without erasing the disk. |

**Nothing is erased before step 5**, so until then you can stop with `Ctrl+C`. You need the disk passphrase to boot. Keep a safe copy so you can unlock the disk.

On `rwslaptop`, the script leaves Citrix and DisplayLink off, because their downloads need a browser.

## 5. After the first login

Run these checks to confirm the root uses `tmpfs`, no services have failed,
and the secrets are available:

```bash
findmnt -no FSTYPE /    # tmpfs
systemctl --failed      # Nothing
ls /run/secrets         # Your secrets
```

1. **Commit and push the new configuration**, because the old one describes a disk that is gone:

   ```bash
   cd ~/nix-config
   git add -A modules/hosts
   git commit -m "feat(hosts): Install with an encrypted ephemeral root"
   git push
   ```

2. Log in again: 1Password, GitHub, Signal, `az login` for Bifrost, and `sudo tailscale up` on `gayming`.
3. Put your own files back.
4. Reboot once more, and check that you can log in and that your files are still there.
5. Erase the stick with your keys.
6. [Add both YubiKeys and a recovery key](docs/security/impermanence.md#unlock-with-both-yubikeys) for
   the disk.
7. On `rwslaptop`, turn on [Citrix](#citrix-workspace) and [DisplayLink](#displaylink).
8. On `gayming`, Basalt downloads its model again. Follow it with `journalctl -fu basalt-prepare`. Its SSH
   key is new too, so on your other computers run `ssh-keygen -R gayming` and `ssh-keygen -R 10.10.50.10`.

`passwd` does not change your password on this layout. See [The password](docs/security/impermanence.md#the-password).

## If something goes wrong

- **The script stops before step 5:** nothing was erased. Fix what it says and start it again.
- **It stops after step 5:** run `sudo umount -R /mnt` and start the script again. It erases the disk again.
- **You cannot log in, or it does not start:** see [Roll back](docs/security/impermanence.md#roll-back).

## Physical security

Shut down the computer when you leave it with people you do not trust.
LUKS2 protects the encrypted data while the computer is off, including if
someone tries to start another operating system or reset a login password.
Keep the computer attended when it is unlocked or suspended.

This setup leaves Secure Boot off so corporate administrators retain firmware
access. Secure Boot can protect against changes to startup software that
could later expose your disk passphrase.

## Citrix Workspace

On `rwslaptop`, complete these steps after the first boot. The package in
`modules/software/citrix.nix` requires the GCC 8 archive
`linuxx64-gcc-8-26.04.10.1.tar.gz`.

1. Open the [Citrix Workspace for Linux download page](https://www.citrix.com/downloads/workspace-app/linux/) in the installed desktop's browser. Select the GCC 8 version `26.04.10.1`, accept the licence agreement, and download the archive.
2. In `~/nix-config/modules/hosts/work-laptop/default.nix`, change the existing
   `citrix.enable = false;` setting to `citrix.enable = true;`. Keep DisplayLink
   disabled until its archive is available.
3. Find the archive name that the enabled package expects, then add your download to the Nix store:

   ```bash
    archive="$(nix eval --raw ~/nix-config#nixosConfigurations.rwslaptop.config.environment.systemPackages --apply 'packages: (builtins.head (builtins.filter (p: (p.pname or "") == "citrix-workspace") packages)).src.name')"
    nix-prefetch-url --name "$archive" "file://$HOME/Downloads/linuxx64-gcc-8-26.04.10.1.tar.gz"
   ```

4. Rebuild the system:

   ```bash
    sudo nixos-rebuild switch --flake ~/nix-config#rwslaptop
   ```

Adjust the downloaded file's path if necessary. The rebuild verifies the archive against the configured hash.
Citrix may reject command-line requests without a browser-issued download URL.

## DisplayLink

To enable DisplayLink after the first boot on `rwslaptop`, open the [Synaptics Ubuntu driver page](https://www.synaptics.com/products/displaylink-graphics/downloads/ubuntu)
in the installed desktop's browser, accept the licence agreement, and download
release 6.3. The package expects the source name `displaylink-630.zip`.

Register the downloaded file, adjusting the example path to its actual filename:

```bash
archive="$(nix eval --raw ~/nix-config#nixosConfigurations.rwslaptop.pkgs.displaylink.src.name)"
nix-prefetch-url --name "$archive" "file://$HOME/Downloads/downloaded-displaylink-6.3.zip"
```

In `~/nix-config/modules/hosts/work-laptop/default.nix`, change the existing
`displaylink.enable = false;` setting to `displaylink.enable = true;`, then rebuild:

```bash
sudo nixos-rebuild switch --flake ~/nix-config#rwslaptop
```

Keep the disabled setting if you do not need DisplayLink. Do not enable either
feature before its matching archive is registered in the installed system's
Nix store.
