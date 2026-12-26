# Install NixOS on gayming or rwslaptop

**WARNING. The installer erases all data on the selected disk.**

To update an existing installation, run `just build <host>`.
Replace `<host>` with `gayming` or `rwslaptop`.

A new installation uses LUKS2 to encrypt the data partition.
The [root filesystem](docs/security/impermanence.md) starts empty at each boot.
NixOS keeps the system, your home directory, and the files in `/persist` on disk.

## 1. Back up your data

Copy these items to another disk or computer.

- Documents, the Obsidian vault, and local game saves
- Repositories with local changes, including `~/nix-config`
- SSH and GPG keys that you keep only on this computer
- Browser profiles that do not synchronise

Open the copies to check them. Transfer your Signal history before you erase the disk.
Remove the computer from the Tailscale admin console. This lets the new installation use the same name.

### Prepare for the installation

| Item | Requirement |
| --- | --- |
| Two USB drives | Use a drive of 4 GB or more for the installer. Use the second drive for the keys. |
| Private age key | Get `~/.config/sops/age/keys.txt` for this host from the computer or 1Password. Do not use the recovery key. |
| GitLab certificate | Get `~/certs/gitlab-at-rws-nl/git-rws-nl-mtls.pem` for GitLab and Bifrost. |
| 1Password | Keep the account password and Emergency Kit available on paper or on your phone. |
| Two-factor authentication | Have your phone or both YubiKeys available for GitHub, Azure, and Tailscale. |
| Second device | Open this guide on another computer or phone. |
| Login password | Select a password for login and `sudo`. |
| Disk passphrase | Save the passphrase in 1Password. You need the passphrase at each boot. |

## 2. Prepare the USB drives

**WARNING. These procedures erase both USB drives.**

### Prepare the installer drive

1. Download the [NixOS minimal ISO](https://nixos.org/download) for x86_64.
2. Calculate the checksum of the ISO file. Use `sha256sum <file>` on Linux or `shasum -a 256 <file>` on macOS.
3. Compare the result with the checksum on the download page. Stop if the values differ.
4. Run the first command for your operating system.
5. Identify the installer drive by its name and size.
6. Replace the example device and ISO file names in the remaining commands.
7. Run the remaining commands for your operating system.

#### Linux

```bash
lsblk -o NAME,SIZE,MODEL,TRAN
sudo umount /dev/sdX*    # Only if it is mounted
sudo dd if=nixos-minimal.iso of=/dev/sdX bs=4M conv=fsync status=progress
```

#### macOS

```bash
diskutil list external
diskutil unmountDisk /dev/diskN
sudo dd if=nixos-minimal.iso of=/dev/rdiskN bs=4m
```

### Prepare the drive for the keys

1. Format the second drive as exFAT or FAT32.
2. Copy the files in the table to the root directory of the second drive.

| File name on the drive | Contents |
| --- | --- |
| `gayming.txt` or `rwslaptop.txt` | Private age key for the selected host |
| `git-rws-nl-mtls.pem` | GitLab certificate and private key |

Keep this drive with you. The files have no encryption.

## 3. Start the installer

1. Disable Secure Boot and Fast Boot in the firmware settings.
2. Disconnect all external disks.
3. Connect the installer drive.
4. Select the installer drive in the UEFI boot menu.
5. Connect a network cable. For Wi-Fi, run `nmtui` instead.
6. Connect the drive that contains the keys.
7. Run these commands.

   ```bash
   nix-shell -p git --run "git clone https://github.com/selenecodes/nix-config.git"
   sudo bash nix-config/install.sh
   ```

## 4. Select the disk and install NixOS

**WARNING. Step 5 erases the selected disk.** To stop before step 5, press `Ctrl+C`.

| Installer step | Action |
| --- | --- |
| 1. Computer | Enter `gayming` or `rwslaptop`. |
| 2. Keys | Select the partition that contains the keys, for example `sdb1`. |
| 3. Password | Enter the login password. |
| 4. Check | Wait for the installer to identify the hardware and check the configuration. |
| 5. Disk | Select the target disk. Check the disk name. Enter the name again to confirm erasure. Enter the disk passphrase. |
| 6. Install | Wait for the installation to finish. If a download fails, use the retry option to keep the disk layout. |

On `rwslaptop`, the installer disables Citrix and DisplayLink. You need a browser to download these packages.

## 5. After the first login

Run these checks. The first command must show `tmpfs`. The second must show no failed units.
The third must list the secrets.

```bash
findmnt -no FSTYPE /    # tmpfs
systemctl --failed      # Nothing
ls /run/secrets         # Your secrets
```

### Save the new configuration

1. Sign in to 1Password and GitHub.
2. Save the new disk configuration in Git.

   ```bash
   cd ~/nix-config
   git add -A modules/hosts
   git commit -m "feat(hosts): Install with an encrypted ephemeral root"
   git push
   ```

3. Sign in to Signal.
4. Run `az login` for Bifrost.
5. On `gayming`, run `sudo tailscale up`.
6. Restore your files from the backup.
7. Restart the computer.
8. Make sure that you can log in and access your files.
9. Erase the USB drive that contains the keys.
10. [Add the recovery key and both YubiKeys](docs/security/impermanence.md#unlock-with-both-yubikeys).

To change the login password, use the [password procedure](docs/security/impermanence.md#the-password).
A change with `passwd` does not survive a restart.

### Complete the host setup

- On `rwslaptop`, install [Citrix Workspace](#citrix-workspace) and [DisplayLink](#displaylink) as necessary.
- On `gayming`, use `journalctl -fu basalt-prepare` to monitor the model download.
  The installation creates a new SSH host key. On each client, remove the old entries with
  `ssh-keygen -R gayming` and `ssh-keygen -R 10.10.50.10`.

## If the installation fails

| Condition | Action |
| --- | --- |
| The installer stops before step 5. | Correct the error. Start the installer again. The disk still contains the original data. |
| The installer stops after step 5. | **A new installation erases the disk again.** Run `sudo umount -R /mnt`. Start the installer again. |
| The system does not start or login fails. | Follow the [recovery instructions](docs/security/impermanence.md#roll-back). |

## Physical security

Shut down the computer before you leave it unattended.
LUKS2 protects the data when the computer is off.
A password reset or a different operating system cannot unlock the encrypted data.

This configuration disables Secure Boot to keep firmware access available to corporate administrators.
Secure Boot can prevent changes to startup software that could expose your disk passphrase.

## Citrix Workspace

Use this procedure on `rwslaptop` after the first boot.
The package in `modules/software/citrix.nix` requires `linuxx64-gcc-8-26.04.10.1.tar.gz`.
Citrix can reject download requests from the command line.

1. Open the [Citrix Workspace download page](https://www.citrix.com/downloads/workspace-app/linux/) in a browser.
2. Select version `26.04.10.1` for GCC 8.
3. Accept the licence agreement.
4. Download the archive.
5. In `~/nix-config/modules/hosts/work-laptop/default.nix`, change `citrix.enable = false;` to `citrix.enable = true;`.
6. Keep DisplayLink disabled until you register its archive.
7. If necessary, correct the download path in the second command.
8. Run these commands to get the source name and register the archive in the Nix store.

   ```bash
    archive="$(nix eval --raw ~/nix-config#nixosConfigurations.rwslaptop.config.environment.systemPackages --apply 'packages: (builtins.head (builtins.filter (p: (p.pname or "") == "citrix-workspace") packages)).src.name')"
    nix-prefetch-url --name "$archive" "file://$HOME/Downloads/linuxx64-gcc-8-26.04.10.1.tar.gz"
   ```

9. Rebuild the system. The build checks the archive against the specified hash.

   ```bash
    sudo nixos-rebuild switch --flake ~/nix-config#rwslaptop
   ```

## DisplayLink

If you do not use DisplayLink, keep this feature disabled on `rwslaptop`.
The package requires release 6.3 with the source name `displaylink-630.zip`.

1. Open the [Synaptics Ubuntu driver page](https://www.synaptics.com/products/displaylink-graphics/downloads/ubuntu) in a browser.
2. Accept the licence agreement.
3. Download release 6.3.
4. Replace the example download path with the path to your file.
5. Register the archive in the Nix store.

   ```bash
   archive="$(nix eval --raw ~/nix-config#nixosConfigurations.rwslaptop.pkgs.displaylink.src.name)"
   nix-prefetch-url --name "$archive" "file://$HOME/Downloads/downloaded-displaylink-6.3.zip"
   ```

6. In `~/nix-config/modules/hosts/work-laptop/default.nix`, change `displaylink.enable = false;` to `displaylink.enable = true;`.
7. Rebuild the system.

   ```bash
   sudo nixos-rebuild switch --flake ~/nix-config#rwslaptop
   ```
