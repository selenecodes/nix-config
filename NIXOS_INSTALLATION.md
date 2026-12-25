# NixOS installation guide

For a **destructive fresh gayming install** with encrypted Btrfs and selective home persistence, use the [reset workflow](reset/README.md).

For an existing unencrypted gayming installation, see the [offline LUKS2 migration](migration/README.md).

`install.sh` performs a clean install. It erases the selected disk and creates a
new LUKS2-encrypted root partition on both `gayming` and `rwslaptop`. For an
existing system, use `just build <host>` to apply configuration changes.

## Prerequisites

1. Back up the target disk.
2. Download the [NixOS minimal ISO](https://nixos.org/download) and flash it to a USB.
3. Bring the matching host's age private identity on separate media. See
   [Bifrost key provisioning](docker/stacks/bifrost/README.md#provision-keys-before-rebuilding).

## Install

Boot the NixOS installer, then run:

```bash
sudo -i
nix-shell -p git nano
git clone https://github.com/selenecodes/nix-config.git
```

### Prepare `rwslaptop` without vendor downloads

The checked-in laptop configuration enables Citrix and DisplayLink. Their
archives require accepting vendor licence agreements, but the minimal installer
has no browser. Disable both features for the initial installation and obtain
the archives after booting into the desktop.

**The installer does not disable these features automatically or check for
missing archives before erasing the disk.** Editing the initial clone's host
configuration is not enough: `install.sh` stages a fresh clone in `/run` and copies it
to `/mnt/etc/nixos/nix-config` after formatting.

Before running it for `rwslaptop`, open `nix-config/install.sh` with `nano`.
Immediately before the line
`info "Running nixos-install without setting a root password..."`, insert:

```bash
if [[ "$HOST" == "rwslaptop" ]]; then
  sed -i \
    -e 's/citrix.enable = true;/citrix.enable = false;/' \
    -e 's/displaylink.enable = true;/displaylink.enable = false;/' \
    /mnt/etc/nixos/nix-config/modules/hosts/work-laptop/default.nix
fi
```

This changes only the installation copy. The installed system keeps both
features disabled until you enable them after first boot. No vendor downloads
or browser are needed during installation. Skip this preparation for `gayming`.

### Run the installer

```bash
bash nix-config/install.sh <host> /path/to/host-age-key.txt
```

Replace `<host>` with `gayming` or `rwslaptop`.

Select a whole disk by name, such as `sda` or `nvme0n1`. The installer rejects
partitions and disks with mounted filesystems or active swap. After two
confirmations it stages the repository, evaluates the selected host's user and
age key path, and checks the disk again before erasing it. Keep the network
connected. The final installation may still need to download packages.

On both hosts, the installer prompts for a
disk-unlock passphrase. Store this passphrase safely: it is required at every
boot. If every configured LUKS passphrase is lost, the encrypted data cannot be
recovered. The EFI `/boot` partition remains unencrypted as required by UEFI.

After `nixos-install` completes, the script prompts you to set the password for
the `selene` user. Complete this prompt before rebooting. If installation was
interrupted after `nixos-install`, set it from the mounted installer environment:

```bash
nixos-enter --root /mnt -c "passwd selene"
```

## After first boot

```bash
sudo mv /etc/nixos/nix-config ~/nix-config
sudo chown -R "$USER:$(id -gn)" ~/nix-config
sudo nixos-rebuild switch --flake ~/nix-config#<host>
```

Replace `<host>` with the host that you installed. Commit the generated `hardware-configuration.nix` file after you move the repository.
For `rwslaptop`, leave Citrix and DisplayLink disabled for this first rebuild.
Then follow the sections below using the installed desktop's browser.

## Physical security

Both hosts use LUKS2 root encryption after a clean install. Someone who boots another operating
system or resets account passwords cannot read the encrypted root filesystem
without its LUKS passphrase. This protection applies while the computer is shut
down. Do not leave the computer unlocked or suspended around untrusted people.

UEFI setup restrictions and Secure Boot are not required for this protection.
Secure Boot is useful if you need to defend against an attacker modifying the
boot chain and later capturing your LUKS passphrase. It is intentionally not
enabled here so corporate administrators retain their existing firmware access.

## Citrix Workspace

After following the installation preparation above, Citrix Workspace is
disabled. Enable it after first boot and register its source before rebuilding.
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

After the installation preparation above, DisplayLink is also disabled.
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
