#!/usr/bin/env bash
# Run the installer with private directories and no real disk tools on PATH.
set -euo pipefail
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
mkdir "$tmp/bin"
for tool in grep mktemp rm install tail awk mkdir cp cat; do
  ln -s "$(command -v "$tool")" "$tmp/bin/$tool"
done
# shellcheck disable=SC2016
sed -e '/^\[\[ \$EUID /d' -e "s|/run/nixos-installer|$tmp/nixos-installer|g; s|/mnt|$tmp/mnt|g" install.sh > "$tmp/install"
printf 'AGE-SECRET-KEY-1%058d\n' 0 > "$tmp/key"

lsblk() {
  case "$2" in
    TYPE,DISK-SEQ)
      if [[ $scenario == rejects_partition_target ]]; then echo 'part 1'
      elif [[ $scenario == detects_disk_replacement && -e $tmp/cloned ]]; then echo 'disk 2'
      else echo 'disk 1'; fi ;;
    MOUNTPOINTS)
      if [[ $scenario == refuses_active_swap ]]; then echo "[SWAP]"; fi
      if [[ $scenario == refuses_mounted_disk || ( $scenario == rechecks_mounts_after_clone && -e $tmp/cloned ) ]]; then
        printf '\n/boot\n'
      fi ;;
    PATH,TYPE,PARTN)
      echo "/dev/$disk disk"
      echo "/dev/${disk}${suffix}1 part 1"
      if [[ $scenario != waits_for_root_partition ]]; then echo "/dev/${disk}${suffix}2 part 2"; fi ;;
    *) echo "test disk" ;;
  esac
}
nix-shell() {
  [[ $scenario != stops_on_clone_failure ]] || return 1
  echo cloned >> "$tmp/cloned"
  mkdir -p "$REPO/modules/hosts/$HOST_DIRECTORY"
  echo fixture > "$REPO/modules/hosts/$HOST_DIRECTORY/hardware-configuration.nix"
}
nix() {
  [[ $scenario != rejects_unknown_host ]] || return 1
  case "${!#}" in
    *.name) echo test ;;
    *.home) echo /home/test ;;
    *.keyFile) echo /home/test/.config/sops/age/keys.txt ;;
  esac
}
parted() { echo "$*" >> "$tmp/partitioned"; }
partprobe() { :; }
udevadm() { :; }
mkfs.fat() { echo "${!#}" > "$tmp/boot"; }
mkfs.ext4() { echo "${!#}" > "$tmp/root"; }
cryptsetup() { echo "$*" >> "$tmp/luks"; }
blkid() { echo test-uuid; }
mount() { :; }
nixos-generate-config() {
  mkdir -p "$tmp/mnt/etc/nixos"
  echo '{}' > "$tmp/mnt/etc/nixos/hardware-configuration.nix"
}
nixos-install() { echo "$*" > "$tmp/installed"; }
nixos-enter() { echo 1000; }
install() {
  # The live ISO runs as root. Skip ownership changes in the test directory.
  if [[ $1 == -d ]]; then mkdir -p "${@:9}"
  elif [[ $3 == -o ]]; then cp "${@:8}"
  else command install "$@"; fi
}
run_installer_case() {
  local scenario=$1
  echo "installer test: $scenario"
  rm -f "$tmp"/{cloned,partitioned,boot,root,installed,luks}
  rm -rf "${tmp:?}/mnt"
  disk=sda suffix='' host=gayming key="$tmp/key"
  if [[ $scenario == encrypts_nvme_root ]]; then disk=nvme0n1 suffix=p host=rwslaptop; fi
  if [[ $scenario == refuses_missing_age_key ]]; then key="$tmp/missing"; fi
  set +e
  # shellcheck disable=SC1091
  (set -e; PATH="$tmp/bin"; source "$tmp/install" "$host" "$key") \
    <<< "$disk"$'\ny\ny\nn' > "$tmp/log" 2>&1
  status=$?
  set -e
  case "$scenario" in
    encrypts_sata_root|encrypts_nvme_root)
      [[ $status == 0 && -f $tmp/installed && $(<"$tmp/cloned") == cloned ]] || { cat "$tmp/log"; exit 1; }
      [[ $(<"$tmp/boot") == "/dev/${disk}${suffix}1" ]]
      root="/dev/${disk}${suffix}2"
      grep -Fxq "luksFormat --type luks2 $root" "$tmp/luks"
      grep -Fxq "open $root cryptroot" "$tmp/luks"
      [[ $(<"$tmp/root") == /dev/mapper/cryptroot ]]
      grep -Fq 'boot.initrd.luks.devices.cryptroot.device = "/dev/disk/by-uuid/test-uuid";' \
        "$tmp"/mnt/etc/nixos/nix-config/modules/hosts/*/hardware-configuration.nix ;;
    waits_for_root_partition) [[ $status != 0 && -e $tmp/partitioned && ! -e $tmp/boot ]] ;;
    *) [[ $status != 0 && ! -e $tmp/partitioned ]] ;;
  esac
  ! compgen -G "$tmp/nixos-installer.*" > /dev/null || exit 1
}

# This test tests missing keys to ensure installation stops before disk changes.
run_installer_case refuses_missing_age_key

# This test tests partition handling to ensure a partition cannot be mistaken for a whole disk.
run_installer_case rejects_partition_target

# This test tests mounted filesystems to ensure mounted filesystems survive installation attempts.
run_installer_case refuses_mounted_disk

# This test tests swap handling to ensure the running system retains its swap device.
run_installer_case refuses_active_swap

# This test tests offline handling to ensure network errors cannot leave an erased disk.
run_installer_case stops_on_clone_failure

# This test tests bad host handling to ensure the chosen output evaluates before partitioning.
run_installer_case rejects_unknown_host

# This test tests late mount handling to ensure a newly mounted disk stays intact.
run_installer_case rechecks_mounts_after_clone

# This test tests disk identity after cloning to ensure a swapped device cannot inherit confirmation.
run_installer_case detects_disk_replacement

# This test tests partition discovery to ensure missing device nodes stop formatting.
run_installer_case waits_for_root_partition

# This test tests SATA device naming to ensure the second partition becomes a LUKS2 root.
run_installer_case encrypts_sata_root

# This test tests NVMe device naming to ensure numbered disk names use the correct partition separator.
run_installer_case encrypts_nvme_root
