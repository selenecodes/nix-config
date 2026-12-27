#!/usr/bin/env bash
# Expand includes at build time so the collection cannot replace the
# abstractions used by other NixOS profiles. Leave the ABI to the parser.
set -euo pipefail
tree=$1
shift
mkdir -p "${out:?}"
for name in "$@"; do
  path=$(awk -v name="$name" '$1 == name {print $2}' "$tree/index")
  if [[ -z $path || ! -f $tree/$path ]]; then
    echo "Missing or ambiguous apparmor.d profile '$name'. See $tree/index" >&2
    exit 1
  fi
  # The NixOS policy state controls complain mode, including on reload.
  apparmor_parser --config-file /dev/null -Q -K -I "$tree" -b "$tree" -p "$tree/$path" |
    sed -E '/^[[:space:]]*profile / {
      s/flags=\(complain\)//
      s/flags=\(complain,/flags=(/
      s/,complain([,)])/\1/
    }' > "$out/$name"
  if ! grep '^profile ' "$out/$name" | grep -F 'nix/store/' >/dev/null; then
    echo "No Nix store attachment in apparmor.d profile '$name'" >&2
    exit 1
  fi
done
