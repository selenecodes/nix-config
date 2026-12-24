#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# NixOS installer
# =============================================================================

RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
BOLD='\033[1m'
RESET='\033[0m'

FLAKE_URL="https://github.com/selenecodes/nix-config.git"

# -----------------------------------------------------------------------------
# Helpers
# -----------------------------------------------------------------------------

info()    { echo -e "${GREEN}==>${RESET} ${BOLD}$*${RESET}"; }
warn()    { echo -e "${YELLOW}warn:${RESET} $*"; }
die()     { echo -e "${RED}error:${RESET} $*" >&2; exit 1; }

confirm() {
  local prompt="$1"
  local answer
  read -rp "$prompt [y/N] " answer
  [[ $answer == [yY] ]]
}

# -----------------------------------------------------------------------------
# Host selection
# -----------------------------------------------------------------------------

[[ $# -ge 1 && $# -le 2 ]] || die "usage: $0 <gayming|rwslaptop> [age-key-file]"
[[ $EUID -eq 0 ]] || die "run this installer as root"

case "$1" in
  gayming)
    HOST="gayming"
    HOST_DIRECTORY="gayming"
    ;;
  rwslaptop)
    HOST="rwslaptop"
    HOST_DIRECTORY="work-laptop"
    ;;
  *) die "unsupported host: $1 (expected gayming or rwslaptop)" ;;
esac

# -----------------------------------------------------------------------------
# Age identity - validate before any disk operations
# -----------------------------------------------------------------------------

AGE_KEY_SOURCE="${2:-}"
if [[ -z "$AGE_KEY_SOURCE" ]]; then
  read -rp "Path to the ${HOST} age private-key file (e.g. /mnt/my-usb/${HOST}.txt): " AGE_KEY_SOURCE
fi
[[ -f "$AGE_KEY_SOURCE" && -r "$AGE_KEY_SOURCE" && -s "$AGE_KEY_SOURCE" ]] ||
  die "age key must be a readable, non-empty regular file"
grep -q '^AGE-SECRET-KEY-1[0-9A-Z]\{58\}$' "$AGE_KEY_SOURCE" ||
  die "file does not contain an age private identity"

STAGING=$(mktemp -d /run/nixos-installer.XXXXXX)
AGE_KEY_STAGED="$STAGING/identity"
cleanup_staging() {
  rm -rf -- "$STAGING"
}
trap cleanup_staging EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# -----------------------------------------------------------------------------
# Disk selection
# -----------------------------------------------------------------------------

echo
echo -e "${BOLD}Available disks:${RESET}"
echo
lsblk -d -o NAME,SIZE,MODEL | grep -v "loop"
echo

read -rp "Enter the disk to install on (e.g. nvme0n1, sda): " DISK_NAME
DISK="/dev/${DISK_NAME}"

[[ "$DISK_NAME" =~ ^[[:alnum:]_-]+$ ]] || die "enter a disk name from the list"
DISK_ID=$(lsblk -dnro TYPE,DISK-SEQ "$DISK")
[[ "$DISK_ID" =~ ^disk[[:space:]][0-9]+$ ]] || die "$DISK must be a whole disk"

check_disk() {
  local mounts current
  current=$(lsblk -dnro TYPE,DISK-SEQ "$DISK")
  [[ "$current" == "$DISK_ID" ]] || die "$DISK changed during installation"
  mounts=$(lsblk -nro MOUNTPOINTS "$DISK")
  [[ -z "$mounts" ]] || die "$DISK or a descendant is mounted or in use as swap"
}
check_disk

DISK_INFO=$(lsblk -d -o SIZE,MODEL "$DISK" 2>/dev/null | tail -1)

# -----------------------------------------------------------------------------
# Confirmation - shown BEFORE anything destructive
# -----------------------------------------------------------------------------

echo
echo -e "${RED}${BOLD}WARNING: This will PERMANENTLY ERASE all data on:${RESET}"
echo -e "  ${BOLD}${DISK}${RESET}  ${DISK_INFO}"
echo
echo "The following will happen:"
echo "  1. GPT partition table written to ${DISK}"
echo "  2. EFI partition (512MB, FAT32, label: boot)"
echo "  3. Root partition encrypted with LUKS (remainder, ext4 label: nixos)"
echo "  4. NixOS hardware config generated"
echo "  5. Validated checkout copied and hardware-configuration.nix replaced"
echo "  6. nixos-install from the staged checkout for ${HOST}"
echo "  7. Age identity copied to the configured host user's sops key path"
echo

confirm "Are you absolutely sure you want to wipe ${DISK}?" || { echo "Aborted."; exit 0; }
confirm "Last chance - wipe ${DISK} and install NixOS?" || { echo "Aborted."; exit 0; }

# Keep a private copy in the live system's /run tmpfs before mounting over /mnt
# (which may hide a USB source). The original file is never moved or deleted.
install -m 0600 -- "$AGE_KEY_SOURCE" "$AGE_KEY_STAGED"

info "Checking the repository and selected host before erasing $DISK..."
REPO="$STAGING/nix-config"
nix-shell -p git --run "git clone $FLAKE_URL $REPO"
HARDWARE_FILE="modules/hosts/$HOST_DIRECTORY/hardware-configuration.nix"
[[ -f "$REPO/$HARDWARE_FILE" ]] || die "repository is missing $HARDWARE_FILE"
HOST_CONFIG="$REPO#nixosConfigurations.${HOST}.config"
if [[ $HOST == rwslaptop ]]; then
  info "Disabling Citrix and DisplayLink for the initial laptop install..."
  LAPTOP_CONFIG="$REPO/modules/hosts/$HOST_DIRECTORY/default.nix"
  # Modify the tracked file so the staged flake and installed checkout agree.
  if ! sed -E 's/^([[:space:]]*(citrix|displaylink)\.enable[[:space:]]*=[[:space:]]*)true([[:space:]]*;)/\1false\3/' \
    "$LAPTOP_CONFIG" > "$STAGING/laptop-config.nix" ||
    ! cat "$STAGING/laptop-config.nix" > "$LAPTOP_CONFIG"; then
    die "could not prepare the laptop configuration"
  fi
  [[ $(nix eval --json "$HOST_CONFIG" --apply \
    'config: !config.myConfig.citrix.enable && !config.myConfig.displaylink.enable') == true ]] ||
    die "could not verify Citrix and DisplayLink are disabled for the laptop install"
fi

info "Reading the configured host user and age key path..."
# Interpolation here belongs to Nix, not Bash.
# shellcheck disable=SC2016
USER_NAME=$(nix eval --raw "$HOST_CONFIG" --apply 'config: config.users.users.${config.myConfig.user.name}.name')
# shellcheck disable=SC2016
USER_HOME=$(nix eval --raw "$HOST_CONFIG" --apply 'config: config.users.users.${config.myConfig.user.name}.home')
AGE_KEY_DEST=$(nix eval --raw "${HOST_CONFIG}.sops.age.keyFile")
[[ "$USER_NAME" =~ ^[a-zA-Z_][a-zA-Z0-9_-]*$ ]] || die "unsupported configured username"
[[ "$USER_HOME" == /* && "$USER_HOME" != / && "$USER_HOME" != *'/../'* && "$USER_HOME" != */.. ]] ||
  die "configured user home must be an absolute, non-root path without parent traversal"
[[ "$AGE_KEY_DEST" == "$USER_HOME/.config/sops/age/keys.txt" ]] ||
  die "configured age key path must be inside the primary user's .config/sops/age directory"

# The download and evaluation can take time. Recheck the confirmed device.
check_disk

# -----------------------------------------------------------------------------
# Partition
# -----------------------------------------------------------------------------

info "Partitioning ${DISK}..."
parted "$DISK" -- mklabel gpt
parted "$DISK" -- mkpart ESP fat32 1MB 512MB
parted "$DISK" -- set 1 esp on
parted "$DISK" -- mkpart primary 512MB 100%

partprobe "$DISK"
udevadm settle
partitions=$(lsblk -nrpo PATH,TYPE,PARTN "$DISK")
partition_path() {
  awk -v number="$1" '$2 == "part" && $3 == number { print $1; count++ }
    END { if (count != 1) exit 1 }' <<< "$partitions"
}
PART_BOOT=$(partition_path 1) || die "expected one EFI partition on $DISK"
PART_ROOT=$(partition_path 2) || die "expected one root partition on $DISK"

# -----------------------------------------------------------------------------
# Format
# -----------------------------------------------------------------------------

info "Formatting partitions..."
mkfs.fat -F 32 -n boot "$PART_BOOT"
info "Encrypting root partition (you will be prompted for a LUKS passphrase)..."
cryptsetup luksFormat --type luks2 "$PART_ROOT"
cryptsetup open "$PART_ROOT" cryptroot
LUKS_UUID=$(blkid -s UUID -o value "$PART_ROOT")
mkfs.ext4 -L nixos -F /dev/mapper/cryptroot

# -----------------------------------------------------------------------------
# Mount
# -----------------------------------------------------------------------------

info "Mounting..."
mount /dev/mapper/cryptroot /mnt
mkdir -p /mnt/boot
mount "$PART_BOOT" /mnt/boot

# -----------------------------------------------------------------------------
# Hardware config
# -----------------------------------------------------------------------------

info "Generating hardware configuration..."
nixos-generate-config --root /mnt

# -----------------------------------------------------------------------------
# Install the same checkout that passed preflight.
cp -a "$REPO" /mnt/etc/nixos/
HARDWARE_CONFIG_DEST="/mnt/etc/nixos/nix-config/$HARDWARE_FILE"
info "Copying generated hardware-configuration.nix into repo..."
{
  printf '_: {\n  nixos.configurations.%s.module = { ... }: {\n    imports = [\n      (\n' "$HOST"
  cat /mnt/etc/nixos/hardware-configuration.nix
  printf '      )\n    ];\n'
  printf '    boot.initrd.luks.devices.cryptroot.device = "/dev/disk/by-uuid/%s";\n' "$LUKS_UUID"
  printf '  };\n}\n'
} > "$HARDWARE_CONFIG_DEST"

# -----------------------------------------------------------------------------
# Install
# -----------------------------------------------------------------------------

info "Running nixos-install without setting a root password..."
nixos-install --flake /mnt/etc/nixos/nix-config#${HOST} --no-root-passwd

# -----------------------------------------------------------------------------
# Provision the age identity before first boot or nixos-rebuild switch
# -----------------------------------------------------------------------------

info "Provisioning the ${HOST} age identity..."
# Resolve numeric ownership inside the installed system, not the live ISO.
USER_UID=$(nixos-enter --root /mnt -c "id -u -- '$USER_NAME'")
USER_GID=$(nixos-enter --root /mnt -c "id -g -- '$USER_NAME'")
[[ "$USER_UID" =~ ^[0-9]+$ && "$USER_GID" =~ ^[0-9]+$ ]] || die "could not resolve installed user ownership"
install -d -m 0755 -o "$USER_UID" -g "$USER_GID" -- "/mnt${USER_HOME}/.config"
install -d -m 0700 -o "$USER_UID" -g "$USER_GID" -- "/mnt${USER_HOME}/.config/sops" "/mnt${USER_HOME}/.config/sops/age"
install -m 0600 -o "$USER_UID" -g "$USER_GID" -- "$AGE_KEY_STAGED" "/mnt${AGE_KEY_DEST}"
rm -f -- "$AGE_KEY_STAGED"

# -----------------------------------------------------------------------------
# User password - must be set before SDDM boots, otherwise you can't log in
# -----------------------------------------------------------------------------

info "Setting password for ${USER_NAME} (you will be prompted)..."
nixos-enter --root /mnt -c "passwd -- '$USER_NAME'"

# -----------------------------------------------------------------------------
# Done
# -----------------------------------------------------------------------------

echo
echo -e "${GREEN}${BOLD}Installation complete.${RESET}"
echo
echo "Next steps after reboot:"
echo "  Age identity is already provisioned at ${AGE_KEY_DEST}."
echo "  sudo mv /etc/nixos/nix-config ~/nix-config"
# Show a literal command for the user to run after reboot.
# shellcheck disable=SC2016
echo '  sudo chown -R "$USER:$(id -gn)" ~/nix-config'
echo "  sudo nixos-rebuild switch --flake ~/nix-config#${HOST}"
echo
warn "Remember to commit the real hardware-configuration.nix back to the repo."
echo
read -rp "Reboot now? [y/N] " answer
if [[ $answer == [yY] ]]; then reboot; fi
