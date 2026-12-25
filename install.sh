#!/usr/bin/env bash
# Fresh install only. The default mode only evaluates and displays the plan.
set -euo pipefail
set +x
umask 077
die() { echo "$*" >&2; exit 1; }
usage="Usage: bash install.sh <gayming|rwslaptop> /dev/disk/by-id/... /path/to/host.age [--erase]"
[[ $# == 3 || $# == 4 ]] || die "$usage"
host=$1
disk=$2
identity=$3
mode=${4:---check}
case "$host" in
  gayming) directory=gayming; policy="root rollback and selective home persistence";;
  rwslaptop) directory=work-laptop; policy="persistent root and home";;
  *) die "$usage";;
esac
[[ $mode == --check || $mode == --erase ]] || die "Unknown mode"
[[ $EUID == 0 && -d /sys/firmware/efi ]] || die "Boot a UEFI installer as root"
grep -Eq '^VARIANT_ID="?installer"?$' /etc/os-release || die "NixOS installation media required"
[[ $disk =~ ^/dev/disk/by-id/(nvme|ata|wwn)-[a-zA-Z0-9._:-]+$ && -L $disk ]] || die "Select one whole disk by stable ID"
for tool in git nix nixos-install age-keygen mkpasswd cryptsetup lsblk findmnt tar; do
  command -v "$tool" >/dev/null || die "Missing $tool"
done
cd "$(dirname "$0")"
repo=$PWD
[[ $identity == /* && -f $identity ]] || die "Use an absolute path to the external age key"
recipient=$(awk -v anchor="&$host" '$2==anchor {print $3}' .sops.yaml)
[[ -n $recipient && $(age-keygen -y "$identity") == "$recipient" ]] || die "Wrong $host identity"
serial=$(lsblk -dnro SERIAL "$disk")
seq=$(lsblk -dnro DISK-SEQ "$disk")
[[ -n $serial && $seq =~ ^[0-9]+$ ]] || die "Cannot identify disk"
check_target() {
  local types mounts label parts
  [[ $(lsblk -dnro TYPE,DISK-SEQ "$disk") == "disk $seq" && $(lsblk -dnro SERIAL "$disk") == "$serial" ]] || die "Disk changed"
  types=$(lsblk -nro TYPE "$disk")
  mounts=$(lsblk -nro MOUNTPOINTS "$disk")
  [[ -z $mounts ]] || die "Mounted device or active swap"
  if grep -Evq '^(disk|part)$' <<<"$types"; then die "Device has active mappings"; fi
  [[ -d /mnt && ! -L /mnt && ! -e /dev/mapper/cryptroot && -z $(ls -A /mnt) ]] || die "Use an empty /mnt and close cryptroot"
  if mountpoint -q /mnt; then die "/mnt is mounted"; fi
  parts=$(lsblk -nrpo PATH "$disk")
  for label in "$host-luks" "$host-esp"; do
    if [[ -e /dev/disk/by-partlabel/$label ]]; then
      grep -Fxq "$(readlink -f "/dev/disk/by-partlabel/$label")" <<<"$parts" || die "$label exists on another disk"
    fi
  done
}
check_target
lsblk -o NAME,SIZE,MODEL,SERIAL,TYPE,FSTYPE,MOUNTPOINTS "$disk"
stage=/run/$host-reset
[[ $(findmnt -nro FSTYPE -T /run) == tmpfs ]] || die "/run must be tmpfs"
mkdir -m700 "$stage"
cleanup() {
  rm -f "$stage/luks" "$stage/age.txt" "$stage/selene.hash"
  rmdir "$stage"
}
trap cleanup EXIT
trap 'exit 130' INT TERM
src=$(mktemp -d "/run/$host-source.XXXXXX")
# Copy tracked working files only. Never send the staging secrets to the store.
git -c safe.directory="$repo" ls-files -z | tar --null -T - -cf - | tar -C "$src" -xf -
if [[ $host == rwslaptop ]]; then
  # Vendor archives require a browser and licence acceptance after first boot.
  sed -i -e 's/citrix.enable = true;/citrix.enable = false;/' \
    -e 's/displaylink.enable = true;/displaylink.enable = false;/' "$src/modules/hosts/$directory/default.nix"
fi
printf 'import ../../../reset/host.nix {host = "%s"; disk = "%s";}\n' "$host" "$disk" >"$src/modules/hosts/$directory/hardware-configuration.nix"
export NIX_CONFIG="experimental-features = nix-command flakes"
build="path:$src#nixosConfigurations.$host.config.system.build"
nix eval --raw "$build.toplevel.drvPath"
echo
formatter=$(nix build --no-link --print-out-paths "$build.destroyFormatMount")
echo "Plan for $host: erase $disk ($serial), 2 GiB ESP, LUKS2, Btrfs, $policy."
if [[ $mode == --check ]]; then
  exit 0
fi
[[ -t 0 && -t 1 ]] || die "Run interactively from the local console"
install -m600 "$identity" "$stage/age.txt"
[[ $(age-keygen -y "$stage/age.txt") == "$recipient" ]] || die "Identity changed"
secret() {
  local first second
  IFS= read -rsp "$1: " first; echo >&2
  IFS= read -rsp "Repeat: " second; echo >&2
  [[ $first == "$second" && ${#first} -ge 16 ]] || die "Mismatch or fewer than 16 characters"
  printf %s "$first"
}
secret "New LUKS recovery passphrase" >"$stage/luks"
secret "Separate selene login password" | mkpasswd -m yescrypt -s >"$stage/selene.hash"
[[ -s $stage/selene.hash ]] || die "Missing login hash"
echo "All partitions on $disk will be deleted. Nothing is copied from the old install."
read -rp "To permanently discard all data, type ERASE $host $serial: " answer
[[ $answer == "ERASE $host $serial" ]] || die "Cancelled"
check_target
unset IN_DISKO_TEST
"$formatter/bin/disko-destroy-format-mount" --yes-wipe-all-disks
rm -f "$stage/luks"
for dir in /mnt /mnt/boot /mnt/persist /mnt/nix /mnt/var/lib /mnt/var/log; do
  mountpoint -q "$dir" || die "Missing mount: $dir"
done
install -d -m700 /mnt/persist/private
install -m600 "$stage/age.txt" "$stage/selene.hash" /mnt/persist/private/
target=/mnt/etc/nixos
if [[ $host == gayming ]]; then target=/mnt/persist/etc/nixos; fi
install -d "$target"
cp -a "$src" "$target/nix-config"
nixos-install --root /mnt --no-root-passwd --flake "path:$src#$host"
sync
echo "Installed. Back up the LUKS header externally and verify the passphrase before rebooting."
