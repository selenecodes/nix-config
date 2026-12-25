#!/usr/bin/env bash
# Run an AI agent in an OpenShell VM on a copy of the current Git project, and get a patch back.
# modules/software/agent-sandbox.nix wraps this script and sets the AGENT_VM_* variables.
set -euo pipefail

usage() {
  cat << 'EOF'
usage: agent-vm [--keep] claude|codex|opencode|shell [arguments...]
       agent-vm login     Store a Claude token in the gateway (make one with `claude setup-token`)

The VM gets the committed history and your uncommitted changes to tracked files. It does not get
untracked files, ignored files, Git settings or hooks. --keep leaves the VM running afterwards.
EOF
}

die() {
  echo "agent-vm: $*" >&2
  exit 1
}

start_gateway() {
  systemctl --user start openshell-gateway.service
  # The first start creates the certificates that the command line tool needs.
  local _
  for _ in {1..60}; do
    if [[ ! -e "${XDG_CONFIG_HOME:-$HOME/.config}/openshell/gateways/openshell/metadata.json" ]]; then
      openshell gateway add "$AGENT_VM_ENDPOINT" --local --name openshell > /dev/null 2>&1 || true
    fi
    openshell status > /dev/null 2>&1 && return
    sleep 0.5
  done
  die "the gateway does not answer. See: journalctl --user -u openshell-gateway"
}

login() {
  local token
  read -rsp "Token from \`claude setup-token\`: " token
  echo
  [[ -n $token ]] || die "no token given"
  # Replace what an earlier login stored.
  if openshell provider get claude-subscription > /dev/null 2>&1; then
    openshell provider delete claude-subscription
  fi
  if openshell profile export claude-subscription > /dev/null 2>&1; then
    openshell profile delete claude-subscription
  fi
  openshell profile import -f "$AGENT_VM_CLAUDE_PROFILE"
  # The tool reads the value from its environment, so it never shows in the process list.
  CLAUDE_CODE_OAUTH_TOKEN=$token openshell provider create \
    --name claude-subscription --type claude-subscription --credential CLAUDE_CODE_OAUTH_TOKEN
}

keep=false
if [[ ${1:-} == --keep ]]; then
  keep=true
  shift
fi

agent=${1:-}
case "$agent" in
  login)
    start_gateway
    login
    exit
    ;;
  claude | codex | opencode) command=("$@") ;;
  shell) command=(bash "${@:2}") ;;
  *)
    usage >&2
    exit 2
    ;;
esac

repo=$(git rev-parse --show-toplevel) || die "run this inside a Git project"
git -C "$repo" rev-parse --verify --quiet HEAD > /dev/null || die "the project has no commits yet"
untracked=$(git -C "$repo" ls-files --others --exclude-standard)
if [[ -n $untracked ]]; then
  echo "agent-vm: these untracked files are not copied (use \`git add\` to include them):" >&2
  printf '%s\n' "$untracked" >&2
fi

start_gateway
extra=()
if [[ $agent == claude ]]; then
  openshell provider get claude-subscription > /dev/null 2>&1 || die "run \`agent-vm login\` first"
  extra=(--provider claude-subscription)
fi

# OpenShell allows at most 19 characters.
name="agent-$(date +%m%d%H%M%S)"
work=$(mktemp -d)
patches="${XDG_STATE_HOME:-$HOME/.local/state}/agent-vm"
patch="$patches/$name.patch"
ref="refs/agent-vm/$name"
created=false
delete=true

# shellcheck disable=SC2329 # The trap below calls it.
cleanup() {
  rm -rf "$work"
  git -C "$repo" update-ref -d "$ref" 2> /dev/null || true
  if $created && $delete; then
    openshell sandbox delete "$name" > /dev/null
  elif $created; then
    echo "agent-vm: the VM is still there. Remove it with: openshell sandbox delete $name" >&2
  fi
}
trap cleanup EXIT

# `git stash create` makes a commit of the uncommitted changes without touching anything else.
base=$(git -C "$repo" stash create)
base=${base:-$(git -C "$repo" rev-parse HEAD)}
git -C "$repo" update-ref "$ref" "$base"
git -C "$repo" bundle create --quiet "$work/project.bundle" "$ref"

created=true
openshell sandbox create --name "$name" --from "$AGENT_VM_IMAGE" --policy "$AGENT_VM_POLICY" \
  --no-auto-providers "${extra[@]}" --detach -- sleep infinity
openshell sandbox upload "$name" "$work/project.bundle" /sandbox/

guest() { openshell sandbox exec --name "$name" --no-tty --no-login-shell -- "$@"; }
# shellcheck disable=SC2016 # These variables belong to the shell in the VM.
guest sh -c 'git init --quiet /sandbox/project && cd /sandbox/project \
  && git fetch --quiet ../project.bundle "$1" && git checkout --quiet -b agent FETCH_HEAD \
  && rm ../project.bundle' sh "$ref" < /dev/null

# From here on the VM holds work, so only delete it once the patch is saved.
delete=false
status=0
openshell sandbox exec --name "$name" --workdir /sandbox/project -- "${command[@]}" || status=$?

# Treat everything that comes back as untrusted: it is only ever saved as a patch file.
mkdir -p "$patches"
chmod 700 "$patches"
# shellcheck disable=SC2016
guest sh -c 'cd /sandbox/project && git add --all && git diff --cached --binary "$1"' sh "$base" \
  < /dev/null > "$patch"
$keep || delete=true

if [[ ! -s $patch ]]; then
  rm "$patch"
  echo "agent-vm: the agent changed nothing"
  exit "$status"
fi
git -C "$repo" apply --stat "$patch"
# Tools on the host run these files, or follow these links, on their own.
if risky=$(grep -aE '^(diff --git .*(\.envrc|\.vscode/|\.claude/|\.codex/|\.husky/|\.pre-commit-config|\.github/|flake\.nix|justfile|Makefile|package\.json)|new (file )?mode 120000)' "$patch"); then
  echo "agent-vm: check these with extra care, tools can run or follow them:"
  printf '%s\n' "$risky" | cat -v
fi
cat << EOF

Review: less $patch
Apply:  git apply --3way $patch
EOF
exit "$status"
