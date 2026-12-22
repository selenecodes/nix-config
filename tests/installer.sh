#!/usr/bin/env bash
# Run the installer with private directories and no real disk tools on PATH.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
mkdir "$tmp/bin"
for tool in grep mktemp rm install tail awk mkdir cp cat sed; do
  ln -s "$(command -v "$tool")" "$tmp/bin/$tool"
done
# shellcheck disable=SC2016
sed -e '/^\[\[ \$EUID /d' -e "s|/run/nixos-installer|$tmp/nixos-installer|g; s|/mnt|$tmp/mnt|g" install.sh > "$tmp/install"
printf 'AGE-SECRET-KEY-1%058d\n' 0 > "$tmp/key"

# Reject in-place editing in the harness, even when GNU sed is on PATH.
sed() {
  local arg
  for arg in "$@"; do
    case "$arg" in
      -i*|--in-place*) echo "installer test: avoid in-place sed" >&2; return 2 ;;
    esac
  done
  command sed "$@"
}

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
nix-shell() {
  [[ $scenario != offline ]] || return 1
  echo cloned >> "$tmp/cloned"
  mkdir -p "$REPO/modules/hosts/$HOST_DIRECTORY"
  echo fixture > "$REPO/modules/hosts/$HOST_DIRECTORY/hardware-configuration.nix"
  if [[ $HOST == rwslaptop ]]; then
    local config="$REPO/modules/hosts/$HOST_DIRECTORY/default.nix"
    cp modules/hosts/work-laptop/default.nix "$config"
    if [[ $scenario == vendor_config_drift ]]; then
      sed 's/citrix\.enable = true;/citrix = { enable = true; };/' "$config" > "$tmp/drifted-config" ||
        return 1
      cat "$tmp/drifted-config" > "$config" || return 1
      grep -Fq 'citrix = { enable = true; };' "$config" || return 1
    fi
  fi
}
vendor_features_disabled() {
  grep -Eq '^[[:space:]]*citrix\.enable = false;$' "$1" &&
    grep -Eq '^[[:space:]]*displaylink\.enable = false;$' "$1"
}
nix() {
  [[ $scenario != bad_host ]] || return 1
  if [[ $2 == --json ]]; then
    [[ $3 == "$REPO#nixosConfigurations.rwslaptop.config" && ! -e $tmp/partitioned ]] || return 1
    if vendor_features_disabled "$REPO/modules/hosts/work-laptop/default.nix"; then
      echo true
    else
      echo false
    fi
    return
  fi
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
nixos-install() {
  if [[ $HOST == rwslaptop ]]; then
    vendor_features_disabled "$tmp/mnt/etc/nixos/nix-config/modules/hosts/work-laptop/default.nix" || return 1
  fi
  echo "$*" > "$tmp/installed"
}
nixos-enter() { echo 1000; }
install() {
  # The live ISO runs as root. Skip ownership changes in the test directory.
  if [[ $1 == -d ]]; then mkdir -p "${@:9}"
  elif [[ $3 == -o ]]; then cp "${@:8}"
  else command install "$@"; fi
}
for scenario in missing_key partition mounted swap offline bad_host vendor_config_drift late_mount replaced missing_part sata nvme; do
  echo "installer test: $scenario"
  rm -f "$tmp"/{cloned,partitioned,boot,root,installed,luks}
  rm -rf "${tmp:?}/mnt"
  disk=sda suffix='' host=gayming key="$tmp/key"
  if [[ $scenario == nvme || $scenario == vendor_config_drift ]]; then
    disk=nvme0n1 suffix=p host=rwslaptop
  fi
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
    vendor_config_drift)
      [[ $status != 0 && ! -e $tmp/partitioned ]]
      grep -Fq 'could not verify Citrix and DisplayLink are disabled' "$tmp/log" ||
        { cat "$tmp/log"; exit 1; } ;;
    missing_part) [[ $status != 0 && -e $tmp/partitioned && ! -e $tmp/boot ]] ;;
    *) [[ $status != 0 && ! -e $tmp/partitioned ]] ;;
  esac
  ! compgen -G "$tmp/nixos-installer.*" > /dev/null || exit 1
done
