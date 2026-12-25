#!/usr/bin/env bash
# Run from recovery media only. No arguments performs read-only checks.
set -euo pipefail
set +x
export LC_ALL=C
die() { echo "$*" >&2; exit 1; }
uuid=613bdf8d-9f16-4368-a61f-7042c9f9daf6
dev=$(readlink -e "/dev/disk/by-uuid/$uuid") || die "Original gayming filesystem not found"
[[ $EUID == 0 && -b $dev ]] || die "Requires root and a block device"
for tool in cryptsetup e2fsck resize2fs dumpe2fs blkid lsblk blockdev; do
  command -v "$tool" >/dev/null || die "Missing $tool"
done
[[ $(blkid -p -s TYPE -o value "$dev") == ext4 ]] || die "Expected plain ext4"
[[ $(blkid -p -s UUID -o value "$dev") == "$uuid" ]] || die "Wrong UUID"
[[ $(lsblk -nrpo NAME "$dev") == "$dev" ]] || die "Device has children"
mounts=$(lsblk -nro MOUNTPOINTS "$dev")
[[ -z $mounts ]] || die "Filesystem mounted"
[[ $(blockdev --getro "$dev") == 0 ]] || die "Read only"
lsblk -o NAME,SIZE,MODEL,SERIAL,FSTYPE,MOUNTPOINTS -s "$dev"
info=$(dumpe2fs -h "$dev")
size=$(awk '/^Block size:/ {print $3}' <<<"$info")
count=$(awk '/^Block count:/ {print $3}' <<<"$info")
free=$(awk '/^Free blocks:/ {print $3}' <<<"$info")
(( size == 4096 && free > 32768 )) || die "Expected 4K blocks and over 128 MiB free"
bytes=$(blockdev --getsize64 "$dev")
(( count*size <= bytes && bytes-count*size < 4096 )) || die "Unexpected geometry or already shrunk"
echo "Checked $dev ($uuid). Will shrink ext4 by 64 MiB and reserve 32 MiB for LUKS2."
(( $# )) || exit 0
[[ $# == 1 && $1 == --convert ]] || die "Use no arguments or --convert"
read -rp "After testing your external backup, type BACKED-UP $dev to continue: " answer
[[ $answer == "BACKED-UP $dev" ]] || die "Cancelled"
IFS= read -rsp "New recovery passphrase: " pass; echo
IFS= read -rsp "Repeat: " again; echo
[[ $pass == "$again" && ${#pass} -ge 16 ]] || die "Mismatch or under 16 bytes"
unset again
e2fsck -f -p "$dev"
resize2fs "$dev" "$((count-16384))"
e2fsck -f -p "$dev"
after=$(dumpe2fs -h "$dev" | awk '/^Block count:/ {print $3}')
(( after == count-16384 )) || die "Unexpected size after shrink"
printf %s "$pass" | cryptsetup reencrypt --encrypt --type luks2 --reduce-device-size 32M --key-file - --batch-mode "$dev"
printf %s "$pass" | cryptsetup open --key-file - "$dev" cryptroot
unset pass
e2fsck -f -p /dev/mapper/cryptroot
resize2fs /dev/mapper/cryptroot
e2fsck -f -p /dev/mapper/cryptroot
cryptsetup close cryptroot
echo "New outer LUKS UUID: $(cryptsetup luksUUID "$dev")"
