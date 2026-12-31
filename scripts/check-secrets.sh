#!/usr/bin/env bash
# Fail when a secrets/*.json in the Git index is not sops-encrypted: all values outside
# the `sops` metadata block must start with ENC[. Used by the pre-commit hook, where the
# index holds the staged files, and by CI, where it holds the checked-out commit.
set -euo pipefail

cd "$(dirname "$0")/.."

while IFS= read -r -d '' file; do
  # shellcheck disable=SC2016 # $p belongs to jq.
  if ! git show ":$file" | nix run --inputs-from . nixpkgs#jq -- -e '
    has("sops") and
    ([del(.sops) | paths(scalars) as $p | getpath($p) | tostring | startswith("ENC[")] | all)
  ' >/dev/null; then
    echo "check-secrets: $file contains unencrypted values; encrypt it with sops." >&2
    exit 1
  fi
done < <(git ls-files -z -- 'secrets/*.json')
