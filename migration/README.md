# Encrypt the existing gayming root

This is an offline conversion of the existing ext4 filesystem. **Never run
`install.sh` for this migration.** It erases the selected disk. Nothing here
is enabled by a normal rebuild. The server needs no access to the PC.

## Rehearse first

From the repository root on Linux with KVM and the Nix daemon, run

```sh
nix build --impure --no-link -L -f migration/test.nix
```

The test uses two isolated QEMU machines, the flake's pinned packages and
a disposable virtio disk. The server is a Linux Docker VM running the Unraid
Compose stack. The client gets a DHCP lease on a test LAN. The test
driver supplies a fake passphrase. Never reuse it. The real machine needs
wired DHCP on enp12s0 (r8169), a stable private server IP and local console
access. Test those separately. The VM shares a read-only Nix store and
doesn't simulate production data volume, firmware or power loss.

## Prepare the recovery USB

Run `nix build --impure -f migration/recovery.nix -o result-recovery`.
The image in `result-recovery/iso/` includes the conversion script and this
guide under `/etc/migration`. It does not autorun. Write it to a dedicated
USB stick during preparation, boot it and run `cd /etc` before using the
relative script paths below. Keep an independent copy of the repository.

## Stage Tang on Unraid

Build on x86_64 Linux and transfer the resulting archive and compose.yaml
over a trusted channel to Unraid.

```sh
nix build --impure -f migration/tang-image.nix -o result-tang
cp -L result-tang gayming-tang.tar.gz
```

On Unraid, choose an unused private directory on persistent storage outside
any exported share. Reserve UID/GID 7654 for it. Keep the server independent
of gayming, including at array startup. Restrict TCP 7654 at the network
boundary to the intended client network **before** publishing the port.
Binding to a LAN IP alone does not prevent routed or VPN access. A person
with a copy of the disk and access to Tang can unlock it. This design has
no TPM requirement.

```sh
docker load -i gayming-tang.tar.gz
# Set TANG_KEYS and TANG_LAN_IP in .env beside compose.yaml.
# Create the chosen directory once as root, mode 0700, owner 7654:7654.
docker compose up -d
docker compose exec -T tang tang-show-keys 7654
```

Record the signing thumbprint directly on the server. Back up the generated
JWK files privately and verify the same thumbprint after a container restart.
Enable stack startup in Unraid and verify it after an array restart. Never
silently trust a changed thumbprint.

## Stop conditions before any physical disk writes

1. Make an independent, encrypted backup of the entire disk including GPT
   and EFI, with services stopped. Verify a restore to separate media.
   Keep the backup disconnected during conversion. Keep recovery credentials
   independent of Unraid. Do not connect a clone with duplicate UUIDs.
2. Boot a current x86_64 NixOS live USB in UEFI mode. Have this tracked repo
   available separately, and confirm the console keyboard layout. Verify
   cryptsetup with LUKS2 reencryption, e2fsprogs, util-linux, nixos-enter,
   network and access to the flake inputs before proceeding. Use stable
   power. The conversion rewrites nearly 2 TB, even unused space.
3. As root from the live USB, run `bash migration/convert.sh` without arguments.
   Compare the printed model, serial, partition and UUID to the backup.
   Expect the original unmounted NVMe partition 2, 4 KiB ext4 blocks and no
   child mappings. Verify partition 1 is the EFI filesystem with UUID
   12CE-A600. Stop on discrepancies, damaged media or uncertain backups.

## Maintenance window only

Run `bash migration/convert.sh --convert` from the live console. The script
asks for explicit confirmation and a new passphrase twice. Use a strong
random ASCII passphrase you can enter with the initrd keyboard layout.
It checks ext4, shrinks by 64 MiB, reserves 32 MiB for LUKS2, encrypts
in place, reopens with the passphrase, checks and expands ext4, then closes
the mapping. The partition boundaries are unchanged. Record the new outer
UUID. Do not reboot into the old generation.

**If interrupted, stop.** Never repeat the conversion, format, or run
filesystem repair on an outer LUKS device. Inspect `cryptsetup luksDump`
from recovery media. Only for a confirmed interrupted LUKS2 reencryption
use `cryptsetup reencrypt --resume-only` on the verified partition. If
uncertain, recover from the verified backup. A boot menu rollback cannot
undo encryption. See the [cryptsetup manual](https://man7.org/linux/man-pages/man8/cryptsetup-reencrypt.8.html).

## Make the existing installation bootable

From the live environment, substitute the actual LUKS UUID. Confirm the
inner UUID still matches the original root before mounting. Save a header
backup to a **separate, secure, mounted** recovery drive. Never put it in
Git. Use a new filename for each backup.

```sh
dev=/dev/disk/by-uuid/REPLACE_WITH_OUTER_UUID
cryptsetup open "$dev" cryptroot
blkid /dev/mapper/cryptroot
cryptsetup luksHeaderBackup "$dev" --header-backup-file /RECOVERY/gayming-before-tang.luks
mount /dev/mapper/cryptroot /mnt
mount /dev/disk/by-uuid/12CE-A600 /mnt/boot
df -h /mnt/boot
```

In the existing checkout under /mnt/home/selene/nix-config, add this entry
inside the **inner** imports list of
`modules/hosts/gayming/hardware-configuration.nix`, next to not-detected.nix.

```nix
(import ../../../migration/gayming.nix {
  luksUUID = "REPLACE_WITH_OUTER_UUID";
})
```

Leave the inner ext4 UUID and EFI UUID alone. Ensure the new migration Nix
files are Git-tracked so the flake includes them. Enter the installed system
with `nixos-enter --root /mnt`. From there run

```sh
cd /home/selene/nix-config
nixos-rebuild boot --flake .#gayming
bootctl list
```

Check the new generation is the default and its initrd fits on the ESP.
If a build or boot fails, keep the USB and use the same open, mount and
rebuild steps to repair it. No old initrd knows how to open the new root.
Exit the chroot, unmount /mnt/boot then /mnt, close cryptroot and reboot.
**Prove a manual passphrase boot before binding Tang.** Check
`findmnt /` and `sudo cryptsetup status cryptroot`.

## Enroll and verify

On gayming, use the stable IPv4 address and independently recorded
thumbprint. Enter your existing passphrase at the prompt. Keep its slot.

```sh
dev=/dev/disk/by-uuid/REPLACE_WITH_OUTER_UUID
sudo clevis luks bind -d "$dev" tang '{"url":"http://LAN_IP:7654","thp":"SERVER_THUMBPRINT"}'
sudo clevis luks list -d "$dev"
sudo cryptsetup open --test-passphrase "$dev"
sudo cryptsetup luksHeaderBackup "$dev" --header-backup-file /RECOVERY/gayming-with-tang.luks
```

Verify the recovery drive is mounted before each backup. Protect all copies
as sensitive material. The Tang binding lives in the LUKS header. No server
secret or passphrase belongs in the initrd. With the server up, reboot and
wait for automatic unlock without typing. Stop Tang and reboot with Ethernet
connected, then enter the passphrase. Repeat with Ethernet unplugged.
The manual prompt runs alongside Clevis. The 50-second network wait allows
for the switch delay and can slow offline boots. Restore Tang and verify
automatic boot again. If keys change, use manual unlock and verify the new
server identity before rebinding. Preserve the manual slot throughout.
