#!/usr/bin/env bash
# Exercise the report without root or changes to the host.
set -eu
cd "$(dirname "$0")/.."
# shellcheck source=scripts/security-report.sh
source scripts/security-report.sh

systemctl() { return 0; }
bootctl() { echo "Secure Boot: enabled"; }
findmnt() {
  case "${*: -1}" in
    /) echo tmpfs ;;
    /persist) echo /dev/mapper/cryptroot ;;
    /nix) echo /dev/plain ;;
    *) return 1 ;;
  esac
}
lsblk() {
  case "${*: -1}" in
    /dev/mapper/cryptroot) printf 'crypt\npart\ndisk\n' ;;
    /dev/plain) printf 'part\ndisk\n' ;;
    *) return 1 ;;
  esac
}
read_privileged() {
  case "$2" in
    -s) printf 'enabled 2\nlost 316\nbacklog 0\nbacklog_limit 8192\n' ;;
    -l) printf '%s\n' '-w /etc/passwd' '-w /etc/group' ;;
    */lsm) echo "$modules" ;;
    */profiles) echo "$sample_profiles" ;;
    *) return 1 ;;
  esac
}

report_boot | grep -F 'ok    /persist is backed by encrypted storage'
report_boot | grep -F 'CHECK no encrypted block device found for /nix'
report_encryption /missing | grep -F 'skip  cannot determine encryption'
audit=$(report_audit)
grep -F 'CHECK 316 audit records lost' <<< "$audit"
grep -F 'ok    backlog 0/8192' <<< "$audit"
grep -F 'ok    audit rules locked' <<< "$audit"
grep -F 'ok    2 audit rules loaded' <<< "$audit"

modules=landlock,yama
report_apparmor | grep -F 'CHECK AppArmor is not active'
modules=landlock,yama,apparmor,bpf
sample_profiles=''
report_apparmor | grep -F 'CHECK AppArmor active but no profiles loaded'
sample_profiles='one (complain)'
report_apparmor | grep -F 'CHECK loaded 1, enforcing 0'
sample_profiles+=$'\ntwo (enforce)'
report_apparmor | grep -F 'ok    loaded 2, enforcing 1, complain 1'

sysctl() { :; }
tool() {
  echo "proc_mem.force_override | cmdline | FAIL: \"$mode\""
  echo 'Config check is finished'
}
mode=ptrace
(set +e; report_kernel) | grep -F 'nothing outside the accepted list'
mode=always
(set +e; report_kernel) | grep -F 'CHECK proc_mem.force_override'
