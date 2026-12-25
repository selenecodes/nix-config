# NixOS installation guide

Use [install.sh](install.sh) only for a **fresh install or deliberate wipe**.
For an initialized machine, skip to [regular rebuilds](#regular-rebuilds).
The installer requires NixOS installation media. Both hosts use manual LUKS2
unlock, encrypted Btrfs and an unencrypted 2 GiB EFI partition.

| Host | What happens on reboot |
| --- | --- |
| `gayming` | Root resets to a blank snapshot. Only [selected home paths](reset/home.nix) and persistent system data survive. |
| `rwslaptop` | Root and the full home directory persist. Citrix and DisplayLink start disabled until you supply their archives. |

On `gayming`, `~/Documents/notes.txt` survives while `~/notes.txt` disappears.
Steam, browser profiles and keyrings persist after the first login. The reset
keeps `/nix`, `/persist`, `/var/lib`, `/var/log` and [selected system paths](reset/rollback.nix).
It does not roll back NixOS generations or recover deleted documents.
See [persistence, hardening and VM tests](reset/README.md) before installing.

## Prepare the installer

1. Save anything you need elsewhere. **Erasing deletes every partition on
   the selected drive**, including any existing persistent data.
2. Bring the [matching SOPS age identity](docker/stacks/bifrost/README.md#provision-keys-before-rebuilding)
   on separate media. Keep it outside the repository and `/mnt`.
3. Boot the [NixOS minimal ISO](https://nixos.org/download) in UEFI mode
   with Secure Boot off for this unsigned boot chain. Connect to the network
   and ensure reliable power.

```bash
sudo -i
nix-shell -p git age mkpasswd cryptsetup
git clone https://github.com/selenecodes/nix-config.git
cd nix-config
lsblk -o NAME,TYPE,SIZE,MODEL,SERIAL,FSTYPE,MOUNTPOINTS
ls -l /dev/disk/by-id/
```

## Check the plan

Use a checkout containing the unified installer. Select `gayming` or
`rwslaptop`, the whole drive's stable NVMe, ATA or WWN link and the
absolute path to the mounted identity. Replace the examples below.
Leave `/mnt` empty and unmounted. The target must have no active mappings,
mounted filesystems or swap.

```bash
host=gayming
disk=/dev/disk/by-id/nvme-REPLACE_WITH_WHOLE_DRIVE_ID
key=/media/keys/gayming.age
bash install.sh "$host" "$disk" "$key"
```

The default run checks the identity, evaluates the staged host and builds
the formatter without partitioning. Verify the host, model, serial and
reboot policy against your intended machine. The installer uses tracked
files in the current checkout and replaces the hardware configuration only
in its staged copy. For `rwslaptop` it also disables both vendor packages
in that copy, so no manual script edits are needed.

## Erase and install

**Only proceed if all data on that drive can be lost.** Run in the same
local console with the verified variables.

```bash
bash install.sh "$host" "$disk" "$key" --erase
```

Choose a strong LUKS passphrase and a separate login password of at least
16 characters each. Confirm by typing `ERASE` followed by the host and
drive serial exactly as displayed. Keep the unlock passphrase safe.
The final install can still fail after formatting. If interrupted, **do
not rerun the wipe**. Inspect the mounts and staged checkout under
`/run/<host>-source.*`. Verify both files in `/mnt/persist/private` before
retrying only the failed installation step. Never put that directory in Git.

Before rebooting, verify the passphrase and save the LUKS header on a
separate secure recovery volume mounted at `/media/recovery`.

```bash
partition="/dev/disk/by-partlabel/$host-luks"
cryptsetup open --test-passphrase "$partition"
mountpoint /media/recovery && cryptsetup luksHeaderBackup "$partition" \
  --header-backup-file "/media/recovery/$host.luks"
```

After boot, check console login, sudo, `findmnt /` and `systemctl --failed`.
On `gayming`, check `nvidia-smi`, `aa-status`, `chronyc authdata`,
`resolvectl status` and `sudo auditctl -l`. Test persistence with disposable
files before relying on it.

## Regular rebuilds

For systems installed with this workflow, keep the root-owned copy at
`/etc/nixos/nix-config`. Apply your edits there and rebuild the matching host.

```bash
host=$(hostname -s)
sudo nixos-rebuild boot --flake "path:/etc/nixos/nix-config#$host"
```

Reboot to activate. Before switching to a Git checkout, carry over the installed
host's `hardware-configuration.nix` and laptop feature settings. The original
ext4 configuration cannot boot this layout. Existing installations that have
not been wiped should keep using their current checkout and hardware file.

On `gayming`, accounts are immutable. To change the login password, run
the following and reboot. Keep `/persist/private` secure.

```bash
sudo sh -c 'umask 077; mkpasswd -m yescrypt > /persist/private/selene.hash.new && mv /persist/private/selene.hash.new /persist/private/selene.hash'
```

## Laptop vendor packages

Use `sudoedit` to change the root-owned laptop configuration below.
Enable each feature only after obtaining its matching archive.

### Citrix Workspace

After following the installation preparation above, Citrix Workspace is
disabled. Enable it after first boot and register its source before rebuilding.
The configured package in `modules/software/citrix.nix` is a GCC 8 override:
it requires `linuxx64-gcc-8-26.04.10.1.tar.gz`, not the GCC 11 archive or the
source returned by `pkgs.citrix-workspace.src`.

1. Open the [Citrix Workspace for Linux download page](https://www.citrix.com/downloads/workspace-app/linux/) in the installed desktop's browser. Select the GCC 8 version `26.04.10.1`, accept the licence agreement, and download the archive.
2. In `/etc/nixos/nix-config/modules/hosts/work-laptop/default.nix`, change the existing
   `citrix.enable = false;` setting to `citrix.enable = true;`. Keep DisplayLink
   disabled until its archive is available.
3. Query the enabled, overridden package and register the downloaded file:

   ```bash
    archive="$(sudo nix eval --raw path:/etc/nixos/nix-config#nixosConfigurations.rwslaptop.config.environment.systemPackages --apply 'packages: (builtins.head (builtins.filter (p: (p.pname or "") == "citrix-workspace") packages)).src.name')"
    nix-prefetch-url --name "$archive" "file://$HOME/Downloads/linuxx64-gcc-8-26.04.10.1.tar.gz"
   ```

4. Rebuild the system:

   ```bash
    sudo nixos-rebuild switch --flake path:/etc/nixos/nix-config#rwslaptop
   ```

Adjust the downloaded file's path if necessary. Registration alone does not
verify that the archive matches the configured hash; the rebuild does that.
Citrix may reject command-line requests without a browser-issued download URL.

### DisplayLink

After the installation preparation above, DisplayLink is also disabled.
Open the [Synaptics Ubuntu driver page](https://www.synaptics.com/products/displaylink-graphics/downloads/ubuntu)
in the installed desktop's browser, accept the licence agreement, and download
the 6.3 release. The required source name is `displaylink-630.zip`, not the 6.2
archive.

Register the downloaded file, adjusting the example path to its actual filename:

```bash
archive="$(sudo nix eval --raw path:/etc/nixos/nix-config#nixosConfigurations.rwslaptop.pkgs.displaylink.src.name)"
nix-prefetch-url --name "$archive" "file://$HOME/Downloads/downloaded-displaylink-6.3.zip"
```

In `/etc/nixos/nix-config/modules/hosts/work-laptop/default.nix`, change the existing
`displaylink.enable = false;` setting to `displaylink.enable = true;`, then rebuild:

```bash
sudo nixos-rebuild switch --flake path:/etc/nixos/nix-config#rwslaptop
```

Keep the disabled setting if you do not need DisplayLink. Do not enable either
feature before its matching archive is registered in the installed system's
Nix store.
