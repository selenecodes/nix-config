#!/usr/bin/env bash
# Installs NixOS on an empty or used computer: an encrypted disk, and a / that is empty after every
# boot. Asks for everything it needs, and checks all of it before it erases the disk.
#
# usage: sudo bash install.sh [gayming|rwslaptop] [folder with your keys]
# The guide is in NIXOS_INSTALLATION.md.
set -euo pipefail

RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
BOLD='\033[1m'
RESET='\033[0m'

step() { echo -e "\n${GREEN}==>${RESET} ${BOLD}$*${RESET}"; }
warn() { echo -e "${YELLOW}warning:${RESET} $*"; }
die()  { echo -e "${RED}error:${RESET} $*" >&2; exit 1; }
confirm() {
  local answer
  read -rp "$1 [y/N] " answer
  [[ $answer == [yY] ]]
}

[[ $# -le 2 ]] || die "usage: $0 [gayming|rwslaptop] [folder with your keys]"
[[ $EUID -eq 0 ]] || die "run this as root: sudo bash install.sh"
[[ -d /sys/firmware/efi ]] || die "start the USB stick in UEFI mode, not in legacy or CSM mode"
[[ -z $(findmnt -rno TARGET /mnt || true) ]] || die "something is mounted on /mnt. Unmount it with: umount -R /mnt"
SOURCE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
[[ -f $SOURCE/flake.nix ]] || die "run install.sh from a clone of the repository"

# Everything private stays in memory and is removed at the end.
STAGING=$(mktemp -d /run/nixos-installer.XXXXXX)
KEYS_MOUNT=/run/nixos-installer-keys
cleanup() {
  rm -rf -- "$STAGING"
  if mountpoint -q "$KEYS_MOUNT"; then umount "$KEYS_MOUNT"; fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Work on a copy, so your clone stays as it is. It belongs to root, because Nix refuses a repository
# of another user.
REPO="$STAGING/nix-config"
cp -a --no-preserve=ownership -- "$SOURCE" "$REPO"

# -----------------------------------------------------------------------------
step "Step 1 of 6: choose the computer"
# -----------------------------------------------------------------------------

HOST=${1:-}
if [[ -z $HOST ]]; then read -rp "Which computer is this? (gayming or rwslaptop) " HOST; fi
case $HOST in
  gayming) HOST_DIRECTORY=gayming ;;
  rwslaptop) HOST_DIRECTORY=work-laptop ;;
  *) die "unknown computer: $HOST (expected gayming or rwslaptop)" ;;
esac

echo "This erases a whole disk. Everything you want to keep must be somewhere else by now."
echo "The list is in NIXOS_INSTALLATION.md, under \"Before you start\"."
confirm "Is everything saved, and did you open the copies to check them?" || { echo "Nothing was changed."; exit 0; }

# -----------------------------------------------------------------------------
step "Step 2 of 6: find your keys"
# -----------------------------------------------------------------------------

KEYS=${2:-}
if [[ -z $KEYS ]]; then
  lsblk -o NAME,SIZE,LABEL,FSTYPE,MOUNTPOINTS
  read -rp "Partition of the USB stick with your keys (e.g. sdb1), or a folder: " KEYS
fi
if [[ $KEYS != /* ]]; then
  [[ $KEYS =~ ^[[:alnum:]_-]+$ ]] || die "enter a partition from the list or a folder that starts with /"
  # Read-only, so nothing on it can change.
  mkdir -p "$KEYS_MOUNT"
  mount -o ro "/dev/$KEYS" "$KEYS_MOUNT"
  KEYS=$KEYS_MOUNT
fi

AGE_KEY="$KEYS/$HOST.txt"
[[ -f $AGE_KEY && -r $AGE_KEY ]] || die "$AGE_KEY is missing. Copy the age key of $HOST to the stick with that name"
grep -q '^AGE-SECRET-KEY-1[0-9A-Z]\{58\}$' "$AGE_KEY" || die "$AGE_KEY is not an age private key"
install -m 0600 -- "$AGE_KEY" "$STAGING/age.txt"

CERT_NAME=git-rws-nl-mtls.pem
if [[ -f $KEYS/$CERT_NAME ]]; then
  for part in 'BEGIN CERTIFICATE' 'PRIVATE KEY'; do
    grep -q "$part" "$KEYS/$CERT_NAME" || die "$KEYS/$CERT_NAME must contain both the certificate and its private key"
  done
  install -m 0600 -- "$KEYS/$CERT_NAME" "$STAGING/$CERT_NAME"
  echo "Found the age key and the GitLab certificate."
else
  warn "no $CERT_NAME in $KEYS. GitLab at work and Bifrost do not work until you add it."
  confirm "Continue without it?" || { echo "Nothing was changed."; exit 0; }
fi

# -----------------------------------------------------------------------------
step "Step 3 of 6: choose your login password"
# -----------------------------------------------------------------------------

export NIX_CONFIG="experimental-features = nix-command flakes"
echo "Downloading the tools for the installation..."
packages=$(nix build --no-link --print-out-paths --inputs-from "$REPO" nixpkgs#{age,alejandra,deadnix,disko,git,mkpasswd}) ||
  die "could not download the tools. Is the network connected?"
while read -r package; do PATH="$package/bin:$PATH"; done <<< "$packages"

[[ $(age-keygen -y "$STAGING/age.txt") == "$(awk -v host="&$HOST" '$2 == host { print $3 }' "$REPO/.sops.yaml")" ]] ||
  die "this age key does not belong to $HOST according to .sops.yaml"

echo "This is for logging in and sudo. The disk gets its own passphrase later."
while true; do
  read -rsp "Password: " password; echo
  read -rsp "Again: " repeated; echo
  if [[ -z $password ]]; then warn "the password cannot be empty"
  elif [[ $password != "$repeated" ]]; then warn "those are not the same, try again"
  else break; fi
done
(umask 077; printf '%s' "$password" | mkpasswd -m yescrypt -s > "$STAGING/password")
unset password repeated
[[ -s $STAGING/password ]] || die "could not make a password hash"

# -----------------------------------------------------------------------------
step "Step 4 of 6: prepare and check the configuration"
# -----------------------------------------------------------------------------

# Detected hardware, with the disks from lib/disks instead of the ones that are mounted now.
# `just lint` wants one boot block, so awk collects those lines.
hardware=$(nixos-generate-config --no-filesystems --show-hardware-config | awk '
  sub(/^  boot\./, "") { boot = boot $0 "\n"; next }
  /^}$/ { print "boot = {\n" boot "};" }
  { print }')
HARDWARE_FILE="$REPO/modules/hosts/$HOST_DIRECTORY/hardware-configuration.nix"
cat > "$HARDWARE_FILE" <<EOF
# Written by install.sh from \`nixos-generate-config --no-filesystems --show-hardware-config\`.
_: {
  nixos.configurations.$HOST.module = {
    imports = [
      ../../../lib/disks/ephemeral-root-mounts.nix
      (
$hardware
      )
    ];
    # / is empty after every boot. See docs/security/impermanence.md.
    myConfig.security.impermanence.enable = true;
  };
}
EOF
deadnix --quiet --edit "$HARDWARE_FILE"
alejandra --quiet "$HARDWARE_FILE"
if [[ $HOST == rwslaptop ]]; then
  # Their downloads need a browser, so they come after the first boot.
  sed -i -E 's/^( *(citrix|displaylink)\.enable = )true;/\1false;/' "$REPO/modules/hosts/$HOST_DIRECTORY/default.nix"
fi

echo "Checking the complete configuration. This takes a few minutes..."
CONFIG="$REPO#nixosConfigurations.$HOST.config"
nix eval --raw "$CONFIG.system.build.toplevel.drvPath" > /dev/null || die "the configuration has a mistake. Nothing was erased"
if [[ $HOST == rwslaptop ]]; then
  [[ $(nix eval --json "$CONFIG.myConfig" --apply 'c: c.citrix.enable || c.displaylink.enable') == false ]] ||
    die "could not turn off Citrix and DisplayLink for the first installation"
fi
USER_NAME=$(nix eval --raw "$CONFIG.myConfig.user.name")
USER_HOME=$(nix eval --raw "$CONFIG.users.users.$USER_NAME.home")
AGE_KEY_PATH=$(nix eval --raw "$CONFIG.sops.age.keyFile")
PASSWORD_PATH=$(nix eval --raw "$CONFIG.users.users.$USER_NAME.hashedPasswordFile")
[[ $USER_HOME == /home/* && $AGE_KEY_PATH == "$USER_HOME/.config/sops/age/keys.txt" && $PASSWORD_PATH == /persist/* ]] ||
  die "the configuration has unexpected paths for the user, age key or password"
echo "The configuration is fine."

# -----------------------------------------------------------------------------
step "Step 5 of 6: choose the disk and erase it"
# -----------------------------------------------------------------------------

lsblk -d -o NAME,SIZE,MODEL,SERIAL,TRAN | grep -v '^loop'
read -rp "Disk to erase (e.g. nvme0n1): " DISK_NAME
[[ $DISK_NAME =~ ^[[:alnum:]_-]+$ ]] || die "enter a disk name from the list"
DISK="/dev/$DISK_NAME"
DISK_ID=$(lsblk -dnro TYPE,DISK-SEQ "$DISK")
[[ $DISK_ID =~ ^disk[[:space:]][0-9]+$ ]] || die "$DISK must be a whole disk"
check_disk() {
  [[ $(lsblk -dnro TYPE,DISK-SEQ "$DISK") == "$DISK_ID" ]] || die "$DISK is now a different disk"
  [[ -z $(lsblk -nro MOUNTPOINTS "$DISK") ]] || die "$DISK is in use. Is it the USB stick?"
}
check_disk
# The new system finds its partitions by these labels.
if lsblk -nrpo PKNAME,PARTLABEL | grep -v "^$DISK " | grep -qE ' (boot|disk-main-root)$'; then
  die "another disk has a partition labelled boot or disk-main-root. Unplug that disk first"
fi

echo
echo -e "${RED}${BOLD}This PERMANENTLY ERASES everything on this disk:${RESET}"
lsblk -o NAME,SIZE,FSTYPE,LABEL,MODEL "$DISK"
echo
read -rp "Type the name of the disk ($DISK_NAME) to erase it: " answer
[[ $answer == "$DISK_NAME" ]] || { echo "Nothing was changed."; exit 0; }
check_disk

echo "Now choose the passphrase for the disk. You type it at every boot."
echo "If you lose it, nobody can get your files back."
# disko stops without a message when the two passphrases are different.
until disko --mode destroy,format,mount --yes-wipe-all-disks --argstr device "$DISK" "$REPO/lib/disks/ephemeral-root.nix"; do
  warn "the disk is not ready. Usually the two passphrases were not the same. Otherwise, the error is above."
  confirm "Try again?" || die "not finished. The disk is erased, so start this script again"
done
for path in /mnt /mnt/boot /mnt/home /mnt/nix /mnt/persist; do
  mountpoint -q "$path" || die "$path is not mounted. The disk was erased, so start this script again"
done

# -----------------------------------------------------------------------------
step "Step 6 of 6: install"
# -----------------------------------------------------------------------------

install -d -m 0700 -- "/mnt$(dirname "$PASSWORD_PATH")"
install -m 0600 -- "$STAGING/password" "/mnt$PASSWORD_PATH"
install -d -m 0700 -- "/mnt$USER_HOME" "/mnt$USER_HOME/.config" "/mnt$USER_HOME/.config/sops" "/mnt$USER_HOME/.config/sops/age"
install -m 0600 -- "$STAGING/age.txt" "/mnt$AGE_KEY_PATH"
if [[ -f $STAGING/$CERT_NAME ]]; then
  install -d -m 0700 -- "/mnt$USER_HOME/certs" "/mnt$USER_HOME/certs/gitlab-at-rws-nl"
  install -m 0600 -- "$STAGING/$CERT_NAME" "/mnt$USER_HOME/certs/gitlab-at-rws-nl/$CERT_NAME"
fi
cp -a -- "$REPO" "/mnt$USER_HOME/nix-config"

# /mnt is in memory, so put large temporary files on the disk.
export TMPDIR=/mnt/persist/install-tmp
mkdir -p "$TMPDIR"
until nixos-install --flake "$REPO#$HOST" --no-root-passwd; do
  warn "the installation stopped. The error is above. Often it is only the network."
  confirm "Try again? This does not erase the disk again." || die "not finished. The disk is erased, so start this script again"
done
rm -rf -- "$TMPDIR"
unset TMPDIR

# Ask the new system for the numbers of the user, because the USB stick has other users.
OWNER=$(nixos-enter --root /mnt -c "id -u -- '$USER_NAME'"):$(nixos-enter --root /mnt -c "id -g -- '$USER_NAME'")
[[ $OWNER =~ ^[0-9]+:[0-9]+$ ]] || die "could not find the user $USER_NAME in the new system"
chown -R "$OWNER" "/mnt$USER_HOME"
sync

echo -e "\n${GREEN}${BOLD}NixOS is installed.${RESET}"
echo "Remove the USB sticks. After the reboot, type the passphrase of the disk and log in as $USER_NAME."
echo "Then follow \"After the first login\" in ~/nix-config/NIXOS_INSTALLATION.md."
if confirm "Reboot now?"; then reboot; fi
