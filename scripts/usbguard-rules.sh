#!/usr/bin/env bash
# Print USBGuard rules for the USB devices that are connected now. Only reads.
# Run it with `just usbguard-rules`. Rules go to stdout, everything else to stderr.
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
hash_only=false
case "${1:-}" in
  "") ;;
  --hash-only) hash_only=true ;;
  *) echo "usage: usbguard-rules [--hash-only]" >&2; exit 2 ;;
esac
[[ $OSTYPE == linux* ]] || { echo "USBGuard only runs on Linux" >&2; exit 2; }

# Hosts that do not use USBGuard yet get it from the pinned nixpkgs.
if command -v usbguard > /dev/null; then
  generated=$(usbguard generate-policy --with-ports)
else
  generated=$(nix shell --inputs-from "$repo" nixpkgs#usbguard --command usbguard generate-policy --with-ports)
fi

if $hash_only; then
  cat >&2 << 'NOTE'
These rules hold no names or serial numbers, so they can go in the public repository.
A hash is made from the serial number too. Someone who knows the device model and how its
serial numbers look could still guess it. Keep the full rules in sops if that matters.

NOTE
else
  cat >&2 << 'NOTE'
WARNING: these rules contain serial numbers, and this repository is PUBLIC. Do not commit them.
Encrypt them with sops, or use `just usbguard-rules --hash-only`. See docs/usb-and-thunderbolt.md.

NOTE
fi

cat << 'RULES'
# The USB controllers of the computer and of Thunderbolt docks. Linux makes these entries itself:
# a real device never has a port named "usb1". What is connected to them still needs a rule.
allow id one-of { 1d6b:0001 1d6b:0002 1d6b:0003 } via-port one-of { "usb1" "usb2" "usb3" "usb4" "usb5" "usb6" "usb7" "usb8" "usb9" "usb10" "usb11" "usb12" "usb13" "usb14" "usb15" "usb16" }
RULES

# Match the whole line, so that a strange device name cannot change the rule.
string='"([^"\\]|\\.)*"'
rule="^allow (id [0-9a-f]{4}:[0-9a-f]{4}) (serial $string) (name $string) (hash $string) parent-hash $string via-port ($string) (with-interface .+) with-connect-type $string\$"
count=0
declare -A seen=()

while IFS= read -r line; do
  [[ -n $line ]] || continue
  if [[ ! $line =~ $rule ]]; then
    echo "Cannot read this rule from USBGuard: $line" >&2
    exit 1
  fi
  id=${BASH_REMATCH[1]} serial=${BASH_REMATCH[2]} name=${BASH_REMATCH[4]} hash=${BASH_REMATCH[6]}
  port=${BASH_REMATCH[9]} interfaces=${BASH_REMATCH[11]}
  [[ $port != '"usb'* ]] || continue
  # Two equal devices without a serial number have the same rule.
  [[ -z ${seen[$hash]:-} ]] || continue
  seen[$hash]=1
  count=$((count + 1))

  echo
  if [[ $serial == 'serial ""' ]]; then
    echo "# No serial number: every device of this model matches. If it always stays in the same port, add: via-port $port"
  fi
  if $hash_only; then
    echo "allow $hash"
    echo "${hash#hash } is $id $name in port $port" >&2
  else
    echo "allow $id $serial $name $hash $interfaces"
  fi
done <<< "$generated"

if ((count == 0)); then
  echo "Found no USB devices" >&2
  exit 1
fi
