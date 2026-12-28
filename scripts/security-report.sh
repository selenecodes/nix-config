#!/usr/bin/env bash
# Print the security state of this host. Only reads. Run it with `just security-report`.
# Also has to work with the Bash 3.2 that macOS ships.
set -uo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
full=false
case "${1:-}" in
  "") ;;
  --full) full=true ;;
  *) echo "usage: security-report [--full]" >&2; exit 2 ;;
esac

section() { printf '\n== %s\n' "$*"; }
ok() { echo "  ok    $*"; }
warn() { echo "  CHECK $*"; }
skip() { echo "  skip  $*"; }
has() { command -v "$1" > /dev/null 2>&1; }
# Run a tool from the pinned nixpkgs, so hosts do not have to install it.
tool() { nix run --inputs-from "$repo" "nixpkgs#$1" -- "${@:2}" 2> /dev/null; }

# Kernel settings that kernel-hardening-checker wants and we leave as they are.
accepted=(
  # Needs a feature we do not use, or breaks normal use.
  cfi efi ia32_emulation lockdown mitigations module.sig_enforce nosmt
  kernel.modules_disabled user.max_user_namespaces
  # The kernel already picks the right value for this CPU. The CPU section shows the result.
  gather_data_sampling indirect_target_selection l1tf mds mmio_stale_data
  reg_file_data_sampling retbleed spec_rstack_overflow spec_store_bypass_disable spectre_bhi
  spectre_v2 spectre_v2_user srbds tsa tsx tsx_async_abort vmscape
  # nix-mineral requests strict, translated DMA.
  iommu
  # Covered by kernel.kptr_restrict=2.
  hash_pointers
  # Different value chosen on purpose.
  fs.suid_dumpable kernel.io_uring_disabled kernel.perf_event_paranoid kernel.sysrq kernel.yama.ptrace_scope
  # A single kernel error should not take the desktop down.
  kernel.oops_limit kernel.warn_limit
)

report_kernel() {
  section "Kernel"
  echo "  running $(uname -r)"
  if [[ $(readlink -f /run/booted-system/kernel) == "$(readlink -f /run/current-system/kernel)" ]]; then
    ok "no newer kernel is waiting for a reboot"
  else
    warn "a different kernel is installed; reboot to use it"
  fi

  section "CPU vulnerabilities"
  local vulnerable
  vulnerable=$(grep -H '^Vulnerable' /sys/devices/system/cpu/vulnerabilities/* | sed 's|.*/||')
  if [[ -z $vulnerable ]]; then ok "all known ones are mitigated"; else
    while IFS= read -r line; do warn "$line"; done <<< "$vulnerable"
  fi

  section "Kernel settings"
  local settings output failures
  settings=$(mktemp)
  sysctl -a > "$settings" 2> /dev/null
  output=$(tool kernel-hardening-checker -c /proc/config.gz -l /proc/cmdline -s "$settings")
  rm -f -- "$settings"
  if [[ $output != *"Config check is finished"* ]]; then
    skip "kernel-hardening-checker did not run"
    return
  fi
  # Build options need a custom kernel, and settings that are "not found" need root to read.
  failures=$(awk -F'|' -v accepted=" ${accepted[*]} " '
    { gsub(/ /, "", $1); gsub(/ /, "", $2) }
    # nix-mineral permits forced writes only under ptrace. Flag any other failing value.
    $1 == "proc_mem.force_override" && $NF ~ /FAIL: "ptrace"[[:space:]]*$/ { next }
    /FAIL/ && $2 == "cmdline" && !index(accepted, " " $1 " ") { print $1 ":" $NF }
    /FAIL/ && $2 == "sysctl" && !/not found/ && !index(accepted, " " $1 " ") { print $1 ":" $NF }
  ' <<< "$output")
  failures=${failures//: FAIL:/ is}
  if [[ -z $failures ]]; then ok "nothing outside the accepted list"; else
    while IFS= read -r line; do warn "$line"; done <<< "$failures"
  fi
}

report_ports() {
  section "Listening on more than this computer (the firewall may still block them)"
  local ports
  if has ss; then
    ports=$(ss -Htulnp | awk '$5 !~ /^(127\.|\[::1\]|\[::ffff:127\.)/ { print $1, $5, $7 }' | sort -u)
  else
    ports=$(lsof -nP -iTCP -sTCP:LISTEN | awk 'NR > 1 && $9 !~ /^(127\.|\[::1\])/ { print "tcp", $9, $1 }' | sort -u)
  fi
  if [[ -z $ports ]]; then ok "nothing"; else
    while IFS= read -r line; do echo "  $line"; done <<< "$ports"
  fi
}

report_services() {
  section "systemd limits on our services (0 is strict, 10 is none; does not cover their containers)"
  local unit score
  for unit in bifrost-compose docker-basalt basalt; do
    score=$(systemd-analyze security --no-pager "$unit.service" 2> /dev/null | sed -n 's/.*Overall exposure level.*: \([0-9.]*\).*/\1/p')
    if [[ -n $score ]]; then echo "  $unit: $score"; else skip "$unit is not on this host"; fi
  done
}

report_startup() {
  section "Startup files that Nix does not manage"
  local path found=false
  while IFS= read -r path; do
    case "$(readlink -f "$path")" in
      /nix/store/*) ;;
      *) warn "$path"; found=true ;;
    esac
  done < <(
    find "$HOME/.config/systemd/user" "$HOME/.config/autostart" "$HOME/Library/LaunchAgents" \
      \( -type f -o -type l \) 2> /dev/null
    for path in .bashrc .bash_profile .bash_login .profile .zshenv .zprofile .zshrc .zlogin \
      .ssh/authorized_keys .ssh/config .ssh/environment .ssh/rc; do
      if [[ -e $HOME/$path ]]; then echo "$HOME/$path"; fi
    done
  )
  $found || ok "none"
}

# Keep the rest of the report (especially the secrets check) under the normal user.
read_privileged() {
  if (( EUID == 0 )); then "$@"; else sudo -n "$@"; fi
}

report_audit() {
  section "Audit"
  local status rules
  if systemctl is-active --quiet auditd; then ok "auditd is running"; else warn "auditd is not running"; fi
  if ! status=$(read_privileged auditctl -s 2>/dev/null); then
    skip "cannot read audit status; run sudo -v and retry"
    return
  fi
  awk '
    $1 ~ /^(enabled|lost|backlog|backlog_limit)$/ && $2 ~ /^[0-9]+$/ { field[$1] = $2 }
    END {
      if (length(field) != 4) { print "  CHECK incomplete audit status"; exit }
      print (field["enabled"] == 2 ? "  ok    audit rules locked" : "  CHECK auditing disabled or rules unlocked")
      print (field["lost"] ? "  CHECK " : "  ok    ") field["lost"] " audit records lost since boot"
      print (field["backlog_limit"] && field["backlog"] >= field["backlog_limit"] ? "  CHECK " : "  ok    ") "backlog " field["backlog"] "/" field["backlog_limit"]
    }
  ' <<< "$status"
  if rules=$(read_privileged auditctl -l 2>/dev/null); then
    if [[ -z $rules || $rules == "No rules" ]]; then
      warn "no audit rules loaded"
    else
      ok "$(wc -l <<< "$rules") audit rules loaded"
    fi
  else
    skip "cannot list audit rules"
  fi
}

report_apparmor() {
  section "AppArmor"
  local lsm profiles
  if ! lsm=$(read_privileged cat /sys/kernel/security/lsm 2>/dev/null); then
    skip "cannot read active security modules; check securityfs and run sudo -v"
  elif [[ ,$lsm, != *,apparmor,* ]]; then
    warn "AppArmor is not active"
  elif ! profiles=$(read_privileged cat /sys/kernel/security/apparmor/profiles 2>/dev/null); then
    skip "AppArmor active but cannot read profiles"
  elif [[ -z $profiles ]]; then
    warn "AppArmor active but no profiles loaded"
  else
    awk '
      / \(enforce\)$/ { enforcing++ }
      / \(complain\)$/ { complain++ }
      END {
        printf "  %sloaded %d, enforcing %d, complain %d\n", (enforcing ? "ok    " : "CHECK "), NR, enforcing, complain
      }
    ' <<< "$profiles"
  fi
}

# Use the local daemon so its PIDs correspond to this host's /proc.
local_docker() {
  docker --host unix:///run/docker.sock "$@"
}

report_docker() {
  section "Docker security"
  local daemon path profiles ids id rows name pid privileged label seccomp
  if ! systemctl is-active --quiet docker.service; then
    skip "Docker is inactive"
    return
  fi

  daemon=$(systemctl show -p MainPID --value docker.service)
  if [[ ! $daemon =~ ^[1-9][0-9]*$ ]] ||
    ! path=$(read_privileged grep -az '^PATH=' "/proc/$daemon/environ" 2>/dev/null | tr -d '\0'); then
    skip "cannot read Docker's PATH; run sudo -v and retry"
  elif PATH="${path#PATH=}" command -v apparmor_parser >/dev/null; then
    ok "apparmor_parser available to Docker"
  else
    warn "apparmor_parser missing from Docker's PATH"
  fi

  if ! profiles=$(read_privileged cat /sys/kernel/security/apparmor/profiles 2>/dev/null); then
    skip "cannot read Docker's AppArmor profile; check securityfs and run sudo -v"
  elif grep -Fxq 'docker-default (enforce)' <<< "$profiles"; then
    ok "docker-default loaded and enforcing"
  else
    warn "docker-default missing or not enforcing"
  fi

  if ! ids=$(local_docker ps -q 2>/dev/null); then
    skip "cannot list local Docker containers"
    return
  elif [[ -z $ids ]]; then
    skip "no running containers"
    return
  fi

  while read -r id; do
    if ! rows=$(local_docker inspect --type container --format '{{.Name}} {{.State.Pid}} {{.HostConfig.Privileged}}' "$id" 2>/dev/null); then
      skip "cannot inspect $id"
      continue
    fi
    read -r name pid privileged <<< "$rows"
    name=${name#/}
    if [[ $privileged == true ]]; then warn "$name runs privileged"; else ok "$name is not privileged"; fi
    if [[ ! $pid =~ ^[1-9][0-9]*$ ]]; then
      skip "$name has no running PID"
      continue
    fi

    # Docker metadata can say docker-default even when the init process is unconfined.
    if ! label=$(read_privileged cat "/proc/$pid/attr/apparmor/current" 2>/dev/null); then
      skip "cannot read $name AppArmor label"
    elif [[ $label == *' (enforce)' ]]; then
      ok "$name AppArmor: $label"
    else
      warn "$name AppArmor: $label"
    fi
    if ! seccomp=$(read_privileged grep '^Seccomp:' "/proc/$pid/status" 2>/dev/null); then
      skip "cannot read $name seccomp mode"
    elif [[ $seccomp =~ ^Seccomp:[[:space:]]+2$ ]]; then
      ok "$name seccomp filter active"
    else
      warn "$name seccomp filter inactive"
    fi
  done <<< "$ids"
}

report_encryption() {
  local mount=$1 source types
  # An exact mount avoids falling back to / when /persist is missing.
  if ! source=$(findmnt -nro SOURCE --nofsroot --mountpoint "$mount" 2>/dev/null) ||
    [[ $source != /dev/* ]] || ! types=$(lsblk -snro TYPE "$source" 2>/dev/null) || [[ -z $types ]]; then
    skip "cannot determine encryption for $mount"
  elif grep -qx crypt <<< "$types"; then
    ok "$mount is backed by encrypted storage"
  else
    warn "no encrypted block device found for $mount"
  fi
}

report_boot() {
  section "Boot and disk"
  if [[ $OSTYPE == darwin* ]]; then
    fdesetup status | sed 's/^/  /'
    csrutil status | sed 's/^/  /'
    return
  fi
  if bootctl status --no-pager 2> /dev/null | grep -q 'Secure Boot: enabled'; then
    ok "Secure Boot is on"
  else
    warn "Secure Boot is off"
  fi
  if [[ $(findmnt -nro FSTYPE --mountpoint /) == tmpfs ]]; then
    report_encryption /persist
    report_encryption /nix
  else
    report_encryption /
  fi
}

report_secrets() {
  section "Secrets that $(id -un) can read"
  local path found=false
  for path in "$HOME/.config/sops/age/keys.txt" "$HOME"/.ssh/id_* "$HOME/.azure/msal_token_cache.json" \
    $(sed -n 's|.*"\([A-Z_]*\)".*|/run/secrets/\1|p' "$repo/docker/stacks/bifrost/credentials.json"); do
    if [[ $path != *.pub && -r $path ]]; then warn "$path"; found=true; fi
  done
  $found || ok "none"
}

report_full() {
  section "Known vulnerabilities rated 9 or higher (includes false alarms)"
  local scan findings
  # Only what this system uses at run time, not the tools that built it.
  scan=$(tool vulnix --closure --json /run/current-system)
  # shellcheck disable=SC2016 # $high belongs to jq.
  if [[ $scan != "["* ]]; then
    skip "vulnix did not run"
  elif findings=$(tool jq -r '.[] | (.cvssv3_basescore // {} | to_entries | map(select(.value >= 9))) as $high
      | select($high | length > 0) | "\(.name): \($high | map(.key) | join(", "))"' <<< "$scan" | sort -u) && [[ -n $findings ]]; then
    while IFS= read -r line; do warn "$line"; done <<< "$findings"
  else
    ok "none"
  fi

  section "Nix store"
  if nix store verify --all --no-trust 2>&1 | sed '/^checking /d'; then ok "no damaged files"; else warn "damaged files, see above"; fi
}

# Allow the report checks to be tested with simulated system output.
if [[ ${BASH_SOURCE[0]} != "$0" ]]; then return; fi

if [[ $OSTYPE != darwin* ]]; then
  report_kernel
  report_audit
  report_apparmor
  if has docker; then report_docker; fi
fi
report_ports
if has systemd-analyze; then report_services; fi
report_startup
report_boot
report_secrets
if $full; then report_full; else echo; echo "Add --full to check for known vulnerabilities and damaged store files (slow)."; fi
