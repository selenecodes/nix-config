#!/usr/bin/env bash
set -euo pipefail
export HOME
HOME=$(mktemp -d)
trap 'rm -rf -- "$HOME"' EXIT
mkdir -p "$HOME/.ssh/nix-hardware"
touch "$HOME/.ssh/nix-hardware/ssh-primary"
reject() {
  if bash scripts/security/yubikey.sh "$@" </dev/null; then exit 1; fi
}
reject enroll ssh primary
reject enroll ../bad spare
reject verify git ../bad
reject verify git recovery
