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
  [[ "${answer,,}" == "y" ]]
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
    ENCRYPT_ROOT=true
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

AGE_KEY_STAGED=""
cleanup_age_key() {
  if [[ -n "$AGE_KEY_STAGED" ]]; then
    rm -f -- "$AGE_KEY_STAGED"
  fi
}
trap cleanup_age_key EXIT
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

[[ -b "$DISK" ]] || die "$DISK is not a block device"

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
if [[ "${ENCRYPT_ROOT:-false}" == true ]]; then
  echo "  3. Root partition encrypted with LUKS (remainder, ext4 label: nixos)"
else
  echo "  3. Root partition (remainder, ext4, label: nixos)"
fi
echo "  4. NixOS hardware config generated"
echo "  5. Repo cloned and hardware-configuration.nix replaced"
echo "  6. nixos-install --flake ${FLAKE_URL}#${HOST}"
echo "  7. Age identity copied to the configured host user's sops key path"
echo

confirm "Are you absolutely sure you want to wipe ${DISK}?" || { echo "Aborted."; exit 0; }
confirm "Last chance - wipe ${DISK} and install NixOS?" || { echo "Aborted."; exit 0; }

# Keep a private copy in the live system's /run tmpfs before mounting over /mnt
# (which may hide a USB source). The original file is never moved or deleted.
AGE_KEY_STAGED=$(mktemp /run/nixos-installer-age.XXXXXX)
install -m 0600 -- "$AGE_KEY_SOURCE" "$AGE_KEY_STAGED"

# =============================================================================
# From here on: destructive actions
# =============================================================================

# Derive partition names (nvme uses p1/p2, sata uses 1/2)
if [[ "$DISK" == *"nvme"* || "$DISK" == *"mmcblk"* ]]; then
  PART_BOOT="${DISK}p1"
  PART_ROOT="${DISK}p2"
else
  PART_BOOT="${DISK}1"
  PART_ROOT="${DISK}2"
fi

# -----------------------------------------------------------------------------
# Partition
# -----------------------------------------------------------------------------

info "Partitioning ${DISK}..."
parted "$DISK" -- mklabel gpt
parted "$DISK" -- mkpart ESP fat32 1MB 512MB
parted "$DISK" -- set 1 esp on
parted "$DISK" -- mkpart primary 512MB 100%

# Give the kernel a moment to register the new partitions
sleep 1
partprobe "$DISK"
sleep 1

# -----------------------------------------------------------------------------
# Format
# -----------------------------------------------------------------------------

info "Formatting partitions..."
mkfs.fat -F 32 -n boot "$PART_BOOT"
if [[ "${ENCRYPT_ROOT:-false}" == true ]]; then
  info "Encrypting root partition (you will be prompted for a LUKS passphrase)..."
  cryptsetup luksFormat --type luks2 "$PART_ROOT"
  cryptsetup open "$PART_ROOT" cryptroot
  ROOT_DEVICE="/dev/mapper/cryptroot"
  LUKS_UUID=$(blkid -s UUID -o value "$PART_ROOT")
else
  ROOT_DEVICE="$PART_ROOT"
fi
mkfs.ext4 -L nixos -F "$ROOT_DEVICE"

# -----------------------------------------------------------------------------
# Mount
# -----------------------------------------------------------------------------

info "Mounting..."
mount "$ROOT_DEVICE" /mnt
mkdir -p /mnt/boot
mount "$PART_BOOT" /mnt/boot

# -----------------------------------------------------------------------------
# Hardware config
# -----------------------------------------------------------------------------

info "Generating hardware configuration..."
nixos-generate-config --root /mnt

# -----------------------------------------------------------------------------
# Clone repo
# -----------------------------------------------------------------------------

info "Cloning config repo..."
nix-shell -p git --run "git clone ${FLAKE_URL} /mnt/etc/nixos/nix-config"

HARDWARE_CONFIG_DEST="/mnt/etc/nixos/nix-config/modules/hosts/${HOST_DIRECTORY}/hardware-configuration.nix"
[[ -d "$(dirname "$HARDWARE_CONFIG_DEST")" ]] || die "repository layout is missing $(dirname "$HARDWARE_CONFIG_DEST")"
info "Copying generated hardware-configuration.nix into repo..."
{
  printf '_: {\n  nixos.configurations.%s.module = { ... }: {\n    imports = [\n      (\n' "$HOST"
  cat /mnt/etc/nixos/hardware-configuration.nix
  printf '      )\n    ];\n'
  if [[ "${ENCRYPT_ROOT:-false}" == true ]]; then
    printf '    boot.initrd.luks.devices.cryptroot.device = "/dev/disk/by-uuid/%s";\n' "$LUKS_UUID"
  fi
  printf '  };\n}\n'
} > "$HARDWARE_CONFIG_DEST"

# -----------------------------------------------------------------------------
# Resolve the primary user and key destination from the selected host
# -----------------------------------------------------------------------------

HOST_CONFIG="/mnt/etc/nixos/nix-config#nixosConfigurations.${HOST}.config"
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
cleanup_age_key
AGE_KEY_STAGED=""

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
[[ "${answer,,}" == "y" ]] && reboot
