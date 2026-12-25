#!/usr/bin/env bash
# Print the security state of this host. Only reads. Run it with `just security-report`.
# `--kernel-config FILE` only checks the build options in a kernel config file, such as the
# `configfile` of a kernel package.
# Also has to work with the Bash 3.2 that macOS ships.
set -uo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
full=false
kernel_config=
case "${1:-}" in
  "") ;;
  --full) full=true ;;
  --kernel-config)
    kernel_config=${2:-}
    if [[ ! -r $kernel_config ]]; then echo "cannot read kernel config: $kernel_config" >&2; exit 2; fi
    ;;
  *) echo "usage: security-report [--full | --kernel-config FILE]" >&2; exit 2 ;;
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
  # Needs a feature we do not use, or breaks normal use. debugfs, init_on_free and lockdown can
  # be turned on in modules/config/security/kernel-optional.nix.
  cfi debugfs efi ia32_emulation init_on_free lockdown mitigations module.sig_enforce nosmt
  bdev_allow_write_mounted proc_mem.force_override kernel.modules_disabled user.max_user_namespaces
  # The kernel already picks the right value for this CPU. The CPU section shows the result.
  gather_data_sampling indirect_target_selection l1tf mds mmio_stale_data pti
  reg_file_data_sampling retbleed spec_rstack_overflow spec_store_bypass_disable spectre_bhi
  spectre_v2 spectre_v2_user srbds tsa tsx tsx_async_abort vmscape
  # Covered by iommu.strict=1 and iommu.passthrough=0. The IOMMU section shows the result.
  intel_iommu iommu
  # Covered by kernel.kptr_restrict=2.
  hash_pointers
  # Different value chosen on purpose.
  kernel.io_uring_disabled kernel.sysrq kernel.yama.ptrace_scope
  # The checker wants 3, which only patched kernels have. 2 is the strictest level here.
  kernel.perf_event_paranoid
  # The checker wants 0. We use -1, which is stricter.
  net.ipv6.conf.all.accept_source_route net.ipv6.conf.default.accept_source_route
  # A single kernel error should not take the desktop down.
  kernel.oops_limit kernel.warn_limit
  # Home networks announce their IPv6 routes this way.
  net.ipv6.conf.all.accept_ra net.ipv6.conf.default.accept_ra
)

# Security options that have to be built into the kernel.
kernel_options=(
  SECURITY_LOCKDOWN_LSM SECURITY_YAMA SECURITY_LANDLOCK SECURITY_APPARMOR SECCOMP SECCOMP_FILTER
  HARDENED_USERCOPY FORTIFY_SOURCE STACKPROTECTOR_STRONG RANDOMIZE_BASE
  RANDOMIZE_KSTACK_OFFSET_DEFAULT SLAB_FREELIST_RANDOM SLAB_FREELIST_HARDENED STRICT_KERNEL_RWX
  STRICT_MODULE_RWX MODULE_SIG MODULE_SIG_FORCE IOMMU_DEFAULT_DMA_STRICT
)

report_kernel_build() {
  section "Kernel build options"
  local config option complete=true
  # Reads compressed and plain files.
  if ! config=$(gzip -cdf "$1" 2> /dev/null) || [[ $config != *CONFIG_* ]]; then
    skip "cannot read $1"
    return
  fi
  for option in "${kernel_options[@]}"; do
    if grep -qx "CONFIG_$option=y" <<< "$config"; then continue; fi
    case $option in
      IOMMU_DEFAULT_DMA_STRICT) echo "  off   $option (we set iommu.strict=1 at boot instead)" ;;
      MODULE_SIG_FORCE) echo "  off   $option (lockdown does this at boot, see kernel-optional.nix)" ;;
      *) warn "$option is off"; complete=false ;;
    esac
  done
  if $complete; then ok "nothing else is missing"; fi
}

report_iommu() {
  section "IOMMU (limits the memory that devices can reach)"
  local types
  types=$(cat /sys/kernel/iommu_groups/*/type 2> /dev/null | sort | uniq -c | sed 's/^ *//')
  if [[ -z $types ]]; then
    warn "it is off, so a device can read all memory"
  elif grep -q identity <<< "$types"; then
    warn "some devices are not limited (identity); for an Intel CPU, see kernel-optional.nix:"
  else
    ok "every device is limited"
  fi
  if [[ -n $types ]]; then
    while IFS= read -r line; do echo "        $line"; done <<< "$types"
  fi
}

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
  if lsblk -sno TYPE "$(findmnt -nvo SOURCE /)" | grep -q crypt; then
    ok "the root disk is encrypted"
  else
    warn "the root disk is not encrypted"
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

if [[ -n $kernel_config ]]; then
  report_kernel_build "$kernel_config"
  exit
fi
if [[ $OSTYPE != darwin* ]]; then
  report_kernel
  report_kernel_build /proc/config.gz
  report_iommu
fi
report_ports
if has systemd-analyze; then report_services; fi
report_startup
report_boot
report_secrets
if $full; then report_full; else echo; echo "Add --full to check for known vulnerabilities and damaged store files (slow)."; fi
