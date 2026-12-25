# Reinstall from scratch with an ephemeral root

A clean install of `gayming` or `rwslaptop` with LUKS2 encryption and a `/` that is empty after every
boot. `/home`, `/nix` and `/persist` stay. [How it works](security/impermanence.md).

**This erases the whole disk.** To take your files and settings along, follow
[Move a host](security/impermanence.md#move-a-host) instead.

## 1. Before you wipe

- Copy what you want to keep: documents, repositories with unpushed work, SSH and GPG keys, the
  Obsidian vault, Signal, browser profiles and game saves that are not in the cloud.
- Put the **age key of this host** on a USB stick: `~/.config/sops/age/keys.txt`. Without it, no secret
  can be decrypted. Try to open the copy on another computer.
- Make sure you can get into 1Password and GitHub without this computer.
- Remove the old device in the Tailscale admin console. Otherwise the new one gets another name.
- Write the [NixOS minimal ISO](https://nixos.org/download) to a second USB stick.
- Turn Secure Boot off in the firmware.

## 2. Start the installer

Boot the USB stick, connect the network cable, and run:

```bash
sudo -i
export NIX_CONFIG="experimental-features = nix-command flakes"
nix-shell -p git nano age mkpasswd
git clone https://github.com/selenecodes/nix-config.git && cd nix-config
host=gayming    # or rwslaptop
```

Mount the stick with the age key. `lsblk` shows its name:

```bash
mkdir -p /usb && mount /dev/sdX1 /usb
age-keygen -y /usb/keys.txt    # Must print the same key as the next line
grep "&$host " .sops.yaml
```

## 3. Turn on the new layout

Open `hardware-configuration.nix` of the host with `nano`. It is in `modules/hosts/gayming/` or
`modules/hosts/work-laptop/`.

1. Remove both `fileSystems` blocks. On `rwslaptop`, also remove the two lines with
   `luks.devices`.
2. Add the layout to the existing `imports`, and turn on the option below it:

   ```nix
   imports = [
     (modulesPath + "/installer/scan/not-detected.nix")
     ../../../lib/disks/ephemeral-root-mounts.nix
   ];
   myConfig.security.impermanence.enable = true;
   ```

3. Only on `rwslaptop`: set `citrix.enable` and `displaylink.enable` to `false` in `default.nix`, next to
   that file. [Turn them on again](../NIXOS_INSTALLATION.md#citrix-workspace) after the installation.

Check the result. Nothing has been erased yet, so you can still fix mistakes:

```bash
nix eval --raw ".#nixosConfigurations.$host.config.system.build.toplevel.drvPath"
```

It must print a path in `/nix/store`.

## 4. Erase and encrypt the disk

Unplug other external disks. Find the **whole disk**, not a partition, and check its model and size:

```bash
lsblk -o NAME,SIZE,MODEL,SERIAL,FSTYPE,PARTLABEL
ls -l /dev/disk/by-id/
disk=/dev/disk/by-id/nvme-...
```

No other disk may have a partition labelled `boot` or `disk-main-root`.

**The next command erases the disk.** It asks you to confirm and to choose a passphrase. You type that
passphrase at every boot. If you lose it, your data is gone.

```bash
nix run --inputs-from . nixpkgs#disko -- --mode destroy,format,mount \
  --argstr device "$disk" lib/disks/ephemeral-root.nix
findmnt -R /mnt    # Must list /mnt, /mnt/boot, /mnt/home, /mnt/nix and /mnt/persist
cryptsetup luksDump /dev/disk/by-partlabel/disk-main-root | grep -E 'Cipher key|PBKDF|Memory'
```

The last command must say `512 bits`, `argon2id` and about `2097152`.

## 5. Add the password, age key and repository

`mkpasswd` asks for your login password once, so type carefully:

```bash
install -d -m 0700 /mnt/persist/passwords
(umask 077; mkpasswd -m yescrypt > /mnt/persist/passwords/selene)
install -D -m 0600 /usb/keys.txt /mnt/home/selene/.config/sops/age/keys.txt
cp -a . /mnt/home/selene/nix-config
chmod 0700 /mnt/home/selene /mnt/home/selene/.config/sops /mnt/home/selene/.config/sops/age
chown -R 1000:100 /mnt/home/selene
```

## 6. Install

```bash
nixos-install --flake ".#$host" --no-root-passwd
```

It must end with `installation finished!`. If it stops, fix the cause and run only this command again.
Do **not** repeat step 4. Then remove the USB sticks and run `reboot`.

## 7. After the first login

```bash
findmnt -no FSTYPE /    # tmpfs
systemctl --failed      # Nothing
ls /run/secrets         # Your secrets
sudo tailscale up       # Only on gayming
```

- **Commit the change** to `hardware-configuration.nix` in `~/nix-config` and push it. An older version
  describes a disk that no longer exists, so do not rebuild from it.
- Reboot once more. Check that you can log in and that your files are still there.
- On `gayming`, Basalt downloads its 18 GB model again. Follow it with `journalctl -fu basalt-prepare`.
- `gayming` has a new SSH key. On your other computers, run `ssh-keygen -R gayming` and
  `ssh-keygen -R 10.10.50.10`.
- [Add both YubiKeys and a recovery key](security/impermanence.md#unlock-with-both-yubikeys).

To change your password later, do not use `passwd`. See [The password](security/impermanence.md#the-password).
If you cannot log in or start, see [Roll back](security/impermanence.md#roll-back).
