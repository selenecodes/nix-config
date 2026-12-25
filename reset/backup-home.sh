#!/usr/bin/env bash
# Back up the same directories we retain across reboots, to an existing Restic repo.
set -euo pipefail
[[ ($# == 1 || ($# == 2 && $2 == --before-wipe)) && $1 == /* && -f $1/config && $EUID != 0 ]] || {
  echo "Run as the desktop user with an existing external Restic repository path [--before-wipe]" >&2
  exit 1
}
repo=$(realpath "$1")
[[ $(stat -c %d "$repo") != "$(stat -c %d "$HOME")" && $repo != "$HOME/"* ]] || {
  echo "Choose an independent backup drive outside home" >&2
  exit 1
}
dirs=$(nix eval --raw --file "$(dirname "$0")/home.nix" --apply '
  cfg: builtins.concatStringsSep "\n"
    (map (entry: if builtins.isString entry then entry else entry.directory)
      cfg.environment.persistence."/persist".users.selene.directories)')
if [[ ${2:-} == --before-wipe ]]; then
  # Archive separately from reboot persistence. Review, don't restore wholesale.
  dirs+=$'\n'".steam/registry.vdf
.config/Signal
.config/Code/Backups
.config/Code/User/History
.local/share/zed/db
.config/skillshare
.agents/skills
.claude/projects
.claude/skills
.claude/file-history
.codex/sessions
.codex/archived_sessions
.codex/skills
.codex/visualizations
.config/Codex/artifact-sessions
.config/Claude/local-agent-mode-sessions
.local/share/opencode
.lmstudio/conversations
.config/wootility
.config/easyeffects
.local/share/easyeffects"
fi
cd "$HOME"
paths=()
while IFS= read -r dir; do
  if [[ -e $dir && ! -L $dir ]]; then
    paths+=("$dir")
  elif [[ -L $dir ]]; then
    echo "Review symlink before backup: $dir" >&2
    exit 1
  else
    echo "Absent: $dir" >&2
  fi
done <<<"$dirs"
(( ${#paths[@]} > 0 )) || exit 1
# Exclude only regenerated Steam data and stale browser locks. Preserve
# complete Proton prefixes and browser databases, including SQLite sidecars.
restic -r "$repo" backup --tag gayming-home \
  --exclude "$HOME/.local/share/Steam/steamapps/shadercache" \
  --exclude "$HOME/.config/google-chrome/Singleton*" \
  --exclude "$HOME/.config/zen/personal/lock" \
  --exclude "$HOME/.config/zen/personal/.parentlock" \
  --exclude "$HOME/.config/zen/personal/user.js" \
  --exclude "$HOME/.config/zen/personal/.keep" \
  --exclude "$HOME/.config/mozilla/firefox/*/lock" \
  --exclude "$HOME/.config/mozilla/firefox/*/.parentlock" \
  -- "${paths[@]}"
restic -r "$repo" check --read-data
