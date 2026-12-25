# NixOS installation guide

## Update an installed host

From your existing checkout, pull the changes and switch the running host.

```bash
cd ~/nix-config
git pull --ff-only
just build "$(hostname -s)"
```

If Git reports a conflict in the disk definition, resolve it before rebuilding.
Use `just preview gayming` to inspect a build or `just boot gayming` to activate
at the next boot. None of these commands partitions a drive. Keep the disk
definition that matches your installation when merging changes.

## Clean install from live media

Only use this section for a new disk or a deliberate wipe. The host defines
its storage in Nix. [Disko](lib/encrypted-disk.nix) provisions the selected
disk once, then `nixos-install` installs the same flake.

| Host | Disk definition | Reboot behavior after installation |
| --- | --- | --- |
| `gayming` | [disk-config.nix](modules/hosts/gayming/disk-config.nix) | Root resets to a blank snapshot. [Selected home paths](modules/hosts/gayming/_home.nix) survive. |
| `rwslaptop` | [disk-config.nix](modules/hosts/work-laptop/disk-config.nix) | Root and the entire home persist. |

Both use a 2 GiB EFI partition, manual LUKS2 unlock, encrypted Btrfs and
[compressed swap and RAM-backed /tmp](modules/config/system/memory.nix).
On `gayming`, `~/Documents/notes.txt` survives while `~/notes.txt` disappears.
Review [persistence and hardening](docs/encrypted-install.md) before installing.

### Choose the disk once

Save anything you need elsewhere. Boot the [NixOS minimal ISO](https://nixos.org/download)
in UEFI mode with Secure Boot off for this unsigned boot chain. Connect to
the network. Mount the matching host's SOPS age identity on separate media
outside the checkout and `/mnt`.

```bash
sudo -i
export NIX_CONFIG="experimental-features = nix-command flakes"
nix-shell -p git age mkpasswd cryptsetup nano
git clone https://github.com/selenecodes/nix-config.git
cd nix-config
host=gayming    # or rwslaptop
lsblk -o NAME,TYPE,SIZE,MODEL,SERIAL,FSTYPE,MOUNTPOINTS
ls -l /dev/disk/by-id/
```

In the selected host's linked `disk-config.nix`, replace `disk = null;`
with the stable path for the **whole drive**, for example
`disk = "/dev/disk/by-id/nvme-REPLACE_ME";`. The null value keeps the
current ext4 definitions usable until that host is reinstalled.
For `rwslaptop`, set `citrix.enable` and `displaylink.enable` to `false` in
[default.nix](modules/hosts/work-laptop/default.nix) until the vendor
archives are available. These edits belong in the installed checkout.

### Check the plan and prepare credentials

Use the actual path to the external identity. Verify the public key matches
the selected host in `.sops.yaml`. Choose a strong login password distinct
from the disk passphrase. Stop if any command fails.

```bash
key=/media/keys/gayming.age
age-keygen -y "$key"
grep "&$host " .sops.yaml
disk=$(nix eval --raw ".#nixosConfigurations.$host.config.disko.devices.disk.main.device")
lsblk -o NAME,TYPE,SIZE,MODEL,SERIAL,FSTYPE,MOUNTPOINTS "$disk"
nix build --no-link ".#nixosConfigurations.$host.config.system.build.toplevel"
nix run --inputs-from . disko -- --dry-run --mode destroy,format,mount --flake ".#$host"
```

Check the serial against the intended hardware. Leave `/mnt` empty and
unmounted. The drive must have no active mappings, mounts or swap.

### Provision and install

**Disko permanently erases the configured drive.** Run this only after
checking the target above. Disko prompts for the LUKS passphrase.

```bash
nix run --inputs-from . disko -- --mode destroy,format,mount --flake ".#$host"
```

Verify the mounts before provisioning credentials. Keep the private key and
password hash outside the flake and Git.

```bash
findmnt -R /mnt
mountpoint /mnt/persist
umask 077
install -d -m700 /mnt/persist/private
install -m600 "$key" /mnt/persist/private/age.txt
mkpasswd -m yescrypt > /mnt/persist/private/selene.hash
test -s /mnt/persist/private/selene.hash
cp -a "$PWD" /mnt/persist/nix-config
umask 022
nixos-install --root /mnt --no-root-passwd --flake ".#$host"
```

If installation fails after formatting, **do not repeat the erase step**.
Inspect the mounts, correct the cause and retry the failed step. Before
rebooting, test the unlock passphrase and save the header on separate
secure recovery media.

```bash
partition="/dev/disk/by-partlabel/$host-luks"
cryptsetup open --test-passphrase "$partition"
mountpoint /media/recovery && cryptsetup luksHeaderBackup "$partition" \
  --header-backup-file "/media/recovery/$host.luks"
```

### First login

Copy the preserved Git checkout into your home as selene. Keep the selected
disk path in version control before using a different clone. A checkout
still configured for ext4 cannot boot the new layout.

```bash
mkdir -p ~/nix-config
sudo cp -a /persist/nix-config/. ~/nix-config/
sudo chown -R "$USER:$(id -gn)" ~/nix-config
cd ~/nix-config
git diff
findmnt /
systemctl --failed
```

On `gayming`, use the instructions below to change the immutable account's password,
then reboot.

```bash
sudo sh -c 'umask 077; mkpasswd -m yescrypt > /persist/private/selene.hash.new && mv /persist/private/selene.hash.new /persist/private/selene.hash'
```

## Laptop vendor packages

Run the commands from `~/nix-config` after first login.

### Citrix Workspace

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
    archive="$(nix eval --raw .#nixosConfigurations.rwslaptop.config.environment.systemPackages --apply 'packages: (builtins.head (builtins.filter (p: (p.pname or "") == "citrix-workspace") packages)).src.name')"
    nix-prefetch-url --name "$archive" "file://$HOME/Downloads/linuxx64-gcc-8-26.04.10.1.tar.gz"
   ```

4. Rebuild the system:

   ```bash
    just build rwslaptop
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
archive="$(nix eval --raw .#nixosConfigurations.rwslaptop.pkgs.displaylink.src.name)"
nix-prefetch-url --name "$archive" "file://$HOME/Downloads/downloaded-displaylink-6.3.zip"
```

In `~/nix-config/modules/hosts/work-laptop/default.nix`, change the existing
`displaylink.enable = false;` setting to `displaylink.enable = true;`, then rebuild:

```bash
just build rwslaptop
```

Keep the disabled setting if you do not need DisplayLink. Do not enable either
feature before its matching archive is registered in the installed system's
Nix store.
