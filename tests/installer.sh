#!/usr/bin/env bash
# Run the installer with private directories and no real disk tools on PATH.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
mkdir "$tmp/bin"
for tool in dirname grep mktemp rm install tail awk mkdir cp cat; do
  ln -s "$(command -v "$tool")" "$tmp/bin/$tool"
done
# shellcheck disable=SC2016
sed -e '/^\[\[ \$EUID /d' -e "s|/run/nixos-installer|$tmp/nixos-installer|g; s|/mnt|$tmp/mnt|g" install.sh > "$tmp/install"
printf 'AGE-SECRET-KEY-1%058d\n' 0 > "$tmp/key"

lsblk() {
  case "$2" in
    TYPE,DISK-SEQ)
      if [[ $scenario == partition ]]; then echo 'part 1'
      elif [[ $scenario == replaced && -e $tmp/cloned ]]; then echo 'disk 2'
      else echo 'disk 1'; fi ;;
    MOUNTPOINTS)
      if [[ $scenario == swap ]]; then echo "[SWAP]"; fi
      if [[ $scenario == mounted || ( $scenario == late_mount && -e $tmp/cloned ) ]]; then
        printf '\n/boot\n'
      fi ;;
    PATH,TYPE,PARTN)
      echo "/dev/$disk disk"
      echo "/dev/${disk}${suffix}1 part 1"
      if [[ $scenario != missing_part ]]; then echo "/dev/${disk}${suffix}2 part 2"; fi ;;
    *) echo "test disk" ;;
  esac
}
git() {
  if [[ $3 == rev-parse ]]; then printf '%040d\n' 1; return; fi
  if [[ $3 == checkout ]]; then [[ $5 == 0000000000000000000000000000000000000001 && $scenario != bad_revision ]]; return; fi
  if [[ $3 == remote ]]; then return 0; fi
  [[ $1 == clone && $2 == --no-local && $3 == --no-checkout ]] || return 1
  [[ $scenario != offline ]] || return 1
  echo cloned >> "$tmp/cloned"
  mkdir -p "$REPO/modules/hosts/$HOST_DIRECTORY"
  echo fixture > "$REPO/modules/hosts/$HOST_DIRECTORY/hardware-configuration.nix"
}
nix() {
  [[ $scenario != bad_host ]] || return 1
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
for scenario in missing_key partition mounted swap bad_revision offline bad_host late_mount replaced missing_part sata nvme; do
  echo "installer test: $scenario"
  rm -f "$tmp"/{cloned,partitioned,boot,root,installed,luks}
  rm -rf "${tmp:?}/mnt"
  disk=sda suffix='' host=gayming key="$tmp/key"
  if [[ $scenario == nvme ]]; then disk=nvme0n1 suffix=p host=rwslaptop; fi
  if [[ $scenario == missing_key ]]; then key="$tmp/missing"; fi
  set +e
  # shellcheck disable=SC1091
  (set -e; PATH="$tmp/bin"; source "$tmp/install" "$host" "$key") \
    <<< "$disk"$'\ny\ny\nn' > "$tmp/log" 2>&1
  status=$?
  set -e
  case "$scenario" in
    sata|nvme)
      [[ $status == 0 && -f $tmp/installed && $(<"$tmp/cloned") == cloned ]] || { cat "$tmp/log"; exit 1; }
      [[ $(<"$tmp/boot") == "/dev/${disk}${suffix}1" ]]
      root="/dev/${disk}${suffix}2"
      grep -Fxq "luksFormat --type luks2 $root" "$tmp/luks"
      grep -Fxq "open $root cryptroot" "$tmp/luks"
      [[ $(<"$tmp/root") == /dev/mapper/cryptroot ]]
      grep -Fq 'boot.initrd.luks.devices.cryptroot.device = "/dev/disk/by-uuid/test-uuid";' \
        "$tmp"/mnt/etc/nixos/nix-config/modules/hosts/*/hardware-configuration.nix ;;
    missing_part) [[ $status != 0 && -e $tmp/partitioned && ! -e $tmp/boot ]] ;;
    *) [[ $status != 0 && ! -e $tmp/partitioned ]] ;;
  esac
  ! compgen -G "$tmp/nixos-installer.*" > /dev/null || exit 1
done
