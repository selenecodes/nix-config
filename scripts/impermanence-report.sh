#!/usr/bin/env bash
# List the files that an ephemeral root would lose: everything on / that is not on the list in
# modules/config/security/impermanence.nix. Only reads. See docs/security/impermanence.md.
#
# usage: impermanence-report.sh [host]
#        impermanence-report.sh --root DIR --kept FILE    # another tree, one kept path per line
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
root=/
host=$(uname -n)
kept_file=
while (($#)); do
  case "$1" in
    --root) root=${2:?--root needs a folder}; shift 2 ;;
    --kept) kept_file=${2:?--kept needs a file}; shift 2 ;;
    -*) sed -n '5,6s/^# //p' "$0" >&2; exit 2 ;;
    *) host=$1; shift ;;
  esac
done
root=$(cd "$root" && pwd)
root=${root%/}

if [[ -n $kept_file ]]; then
  kept_list=$(< "$kept_file")
else
  option="$repo#nixosConfigurations.$host.config.myConfig.security.impermanence.keptPaths"
  kept_list=$(nix eval --raw "$option" --apply 'builtins.concatStringsSep "\n"')
fi
mapfile -t kept <<< "$kept_list"
# An empty list would report everything, or nothing. Neither is an answer.
[[ -n ${kept[0]} ]] || { echo "error: the list of kept paths is empty" >&2; exit 1; }

# Not real files, or empty after a boot on every system.
kept+=(/dev /proc /run /sys /tmp)
# Written again by NixOS at every boot. The password is a special case: see the guide.
kept+=(/etc/.clean /etc/.updated /etc/NIXOS /etc/group /etc/mtab /etc/passwd /etc/resolv.conf /etc/shadow /etc/subgid /etc/subuid /etc/sudoers)
kept+=(/var/.updated /var/lock /var/run)

# Another filesystem or bind mount on top of / is not part of /, so resetting / does not touch it.
# For example a USB disk, a network share or the filesystems of running containers.
while read -r _ _ _ _ mounted _; do
  mounted=$(printf '%b' "$mounted")
  if [[ $mounted == "$root"/?* ]]; then kept+=("${mounted#"$root"}"); fi
done < /proc/self/mountinfo

skip=()
for path in "${kept[@]}"; do
  # find reads these as patterns, so take special characters literally.
  pattern=$(printf '%s' "$root$path" | sed 's/[][*?\\]/\\&/g')
  skip+=(-path "$pattern" -o)
done
unset 'skip[-1]'

read_as=()
if [[ -z $root && $EUID -ne 0 ]]; then
  echo "Some files are only readable by root, so this asks for sudo." >&2
  read_as=(sudo)
fi

# NixOS makes the links into the store again, so only list real files and other links.
result=$("${read_as[@]}" find "${root:-/}" \( "${skip[@]}" \) -prune -o \
  \( -type f -o -type l ! -lname '/nix/store/*' ! -lname '/etc/static*' \) -printf '%s\t/%P\n')

if [[ -z $result ]]; then
  echo "Nothing would be lost."
  exit 0
fi
echo "These files would be gone after a reboot (size, path):"
sort -t $'\t' -k 2 <<< "$result" | numfmt --field=1 --to=iec --delimiter=$'\t'
