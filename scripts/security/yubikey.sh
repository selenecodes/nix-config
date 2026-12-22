#!/usr/bin/env bash
# Enroll each token separately. Never write credential handles to the checkout.
set -euo pipefail
umask 077
action=${1:-}
role=${2:-}
slot=${3:-}
case "$role" in ssh|git) ;; *) echo "role must be ssh or git" >&2; exit 2 ;; esac
case "$slot" in primary|spare|recovery) ;; *) echo "unknown token slot" >&2; exit 2 ;; esac
dir="$HOME/.ssh/nix-hardware"
key="$dir/$role-$slot"
case "$action" in
  enroll)
    mkdir -p "$dir"
    [[ ! -e $key && ! -e $key.pub ]] || { echo "slot already enrolled" >&2; exit 1; }
    ssh-keygen -t ed25519-sk -O verify-required -O resident \
      -O "application=ssh:nix-$role-$slot" -C "nix-$role-$slot" -f "$key"
    ;;
  verify) ;;
  *) exit 2 ;;
esac
[[ -f $key && -f $key.pub ]] || { echo "missing credential" >&2; exit 1; }
read -r algorithm data _ < "$key.pub"
[[ $algorithm == sk-ssh-ed25519@openssh.com ]] || exit 1
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
printf 'enrollment %s %s %s\n' "$role" "$slot" "$scratch" > "$scratch/message"
printf 'local %s %s\n' "$algorithm" "$data" > "$scratch/signers"
unset SSH_AUTH_SOCK
ssh-keygen -Y sign -f "$key" -n nix-enrollment "$scratch/message"
ssh-keygen -Y verify -f "$scratch/signers" -I local -n nix-enrollment \
  -s "$scratch/message.sig" < "$scratch/message"
ssh-keygen -lf "$key.pub"
printf 'Public credential for review: %s.pub\n' "$key"
