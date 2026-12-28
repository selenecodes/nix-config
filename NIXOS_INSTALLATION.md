# NixOS installation guide

How to wipe `gayming` or `rwslaptop` and install it again. `install.sh` asks for everything it needs,
encrypts the disk with LUKS2, and sets up a `/` that is [empty after every boot](docs/security/impermanence.md).
Your home folder, the system and the state on `/persist` stay.

**This erases the whole disk.** For a computer that already runs, use `just build <host>` instead.

## 1. Before you start

**Save what you want to keep** on another disk or computer, and open the copies to check them:

- Documents, the Obsidian vault, and game saves that are not in the cloud.
- Repositories with changes that you did not push, including `~/nix-config`.
- SSH and GPG keys that are not in 1Password or on a YubiKey.
- Browser profiles that do not sync, and Signal. Without a transfer, its history is gone.

**Have these at hand:**

| What | Where to find it |
| --- | --- |
| Two USB sticks | One for the installer (4 GB or more), one for your keys. Both get erased. |
| Age key of this computer | `~/.config/sops/age/keys.txt` on this computer, or 1Password. Not the recovery key. |
| GitLab certificate | `~/certs/gitlab-at-rws-nl/git-rws-nl-mtls.pem`. Without it, GitLab at work and Bifrost do not work. |
| 1Password account | Your password **and** the Emergency Kit, on paper or on your phone. |
| Two-factor codes | Your phone or both YubiKeys, for GitHub, Azure and Tailscale. |
| Another computer or phone | To read this guide during the installation. |
| A disk passphrase and a login password | Choose them now, and save the passphrase in 1Password. |
| Only on `rwslaptop` | A browser download of [Citrix](#citrix-workspace) and [DisplayLink](#displaylink), after the installation. |

Remove this computer from the Tailscale admin console, or it comes back under another name.

## 2. Make the USB sticks

### The installer

Download the [NixOS minimal ISO](https://nixos.org/download) for x86_64 and compare its checksum with
the one on that page (`sha256sum <file>`, or `shasum -a 256 <file>` on the Mac). Then write it to the
first stick. **This erases the stick**, so check its name and size first.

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

### Your keys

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

## 4. Follow the steps

| Step | What you do |
| --- | --- |
| 1. Computer | Type `gayming` or `rwslaptop`. |
| 2. Keys | Choose the partition of the stick with your keys, such as `sdb1`. |
| 3. Password | Choose the password for logging in and `sudo`. |
| 4. Check | Wait. It detects the hardware and checks the complete configuration. |
| 5. Disk | Choose the disk, type its name again to **erase it**, and choose the disk passphrase. If you type it differently the second time, it asks to try again. |
| 6. Install | Wait. If the network fails, it can try again without erasing the disk. |

**Nothing is erased before step 5**, so until then you can stop with `Ctrl+C`. You type the disk
passphrase at every boot. If you lose it, nobody can get your files back.

On `rwslaptop`, the script leaves Citrix and DisplayLink off, because their downloads need a browser.

## 5. After the first login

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

Both hosts use LUKS2 root encryption after a clean install. Someone who boots another operating
system or resets account passwords cannot read the encrypted root filesystem
without its LUKS passphrase. This protection applies while the computer is shut
down. Do not leave the computer unlocked or suspended around untrusted people.

UEFI setup restrictions and Secure Boot are not required for this protection.
Secure Boot is useful if you need to defend against an attacker modifying the
boot chain and later capturing your LUKS passphrase. It is intentionally not
enabled here so corporate administrators retain their existing firmware access.

The installer USB stick is not signed, so keep Secure Boot off during the installation. To turn it on
afterwards, or to unlock the disk with a YubiKey, see [Secure Boot and disk unlock](docs/security/secure-boot.md).

## Citrix Workspace

After the installation, Citrix Workspace is disabled. Enable it after first boot and register its source before rebuilding.
The configured package in `modules/software/citrix.nix` is a GCC 8 override:
it requires `linuxx64-gcc-8-26.04.10.1.tar.gz`, not the GCC 11 archive or the
source returned by `pkgs.citrix-workspace.src`.

1. Open the [Citrix Workspace for Linux download page](https://www.citrix.com/downloads/workspace-app/linux/) in the installed desktop's browser. Select the GCC 8 version `26.04.10.1`, accept the licence agreement, and download the archive.
2. In `~/nix-config/modules/hosts/work-laptop/default.nix`, change the existing
   `citrix.enable = false;` setting to `citrix.enable = true;`. Keep DisplayLink
   disabled until its archive is available.
3. Query the enabled, overridden package and register the downloaded file:

   ```bash
    archive="$(nix eval --raw ~/nix-config#nixosConfigurations.rwslaptop.config.environment.systemPackages --apply 'packages: (builtins.head (builtins.filter (p: (p.pname or "") == "citrix-workspace") packages)).src.name')"
    nix-prefetch-url --name "$archive" "file://$HOME/Downloads/linuxx64-gcc-8-26.04.10.1.tar.gz"
   ```

4. Rebuild the system:

   ```bash
    sudo nixos-rebuild switch --flake ~/nix-config#rwslaptop
   ```

Adjust the downloaded file's path if necessary. Registration alone does not
verify that the archive matches the configured hash; the rebuild does that.
Citrix may reject command-line requests without a browser-issued download URL.

## DisplayLink

After the installation, DisplayLink is also disabled.
Open the [Synaptics Ubuntu driver page](https://www.synaptics.com/products/displaylink-graphics/downloads/ubuntu)
in the installed desktop's browser, accept the licence agreement, and download
the 6.3 release. The required source name is `displaylink-630.zip`, not the 6.2
archive.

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
