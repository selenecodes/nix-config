#!/usr/bin/env bash
# Exercise the report without root or changes to the host.
set -eu
cd "$(dirname "$0")/../.."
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

# This test tests mount ancestry to ensure plaintext disks are flagged.
report_boot | grep -F 'ok    /persist is backed by encrypted storage'
report_boot | grep -F 'CHECK no encrypted block device found for /nix'
report_encryption /missing | grep -F 'skip  cannot determine encryption'
# This test tests audit counters to ensure dropped records are visible.
audit=$(report_audit)
grep -F 'CHECK 316 audit records lost' <<< "$audit"
grep -F 'ok    backlog 0/8192' <<< "$audit"
grep -F 'ok    audit rules locked' <<< "$audit"
grep -F 'ok    2 audit rules loaded' <<< "$audit"

# This test tests profile modes to ensure complain mode is distinct from enforcement.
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
# This test tests kernel exceptions to ensure only accepted values pass.
mode=ptrace
(set +e; report_kernel) | grep -F 'nothing outside the accepted list'
mode=always
(set +e; report_kernel) | grep -F 'CHECK proc_mem.force_override'

# Docker's configured profile can disagree with the running process.
systemctl() {
  case "$1" in
    is-active) return 0 ;;
    show) echo 123 ;;
  esac
}
local_docker() {
  case "$1" in
    ps) echo abc ;;
    inspect) echo "/example 456 $priv" ;;
  esac
}
read_privileged() {
  case "${*: -1}" in
    /proc/123/environ) printf 'PATH=%s\0' "$parser_dir" ;;
    */profiles) echo "$sample_profiles" ;;
    /proc/456/attr/apparmor/current) echo "$actual" ;;
    /proc/456/status) printf 'Seccomp:\t%s\n' "$filter" ;;
    *) return 1 ;;
  esac
}
# This test tests an unrestricted container to ensure missing protections are flagged.
parser_dir=/missing
sample_profiles='runc (unconfined)'
actual='runc (unconfined)'
priv=true
filter=0
result=$(report_docker)
grep -F 'CHECK apparmor_parser missing' <<< "$result"
grep -F 'CHECK docker-default missing' <<< "$result"
grep -F 'CHECK example AppArmor: runc (unconfined)' <<< "$result"
grep -F 'CHECK example runs privileged' <<< "$result"
grep -F 'CHECK example seccomp filter inactive' <<< "$result"

# This test tests an enforcing container to ensure active filters are recognized.
parser_dir=$(mktemp -d)
trap 'rm -f "$parser_dir/apparmor_parser"; rmdir "$parser_dir"' EXIT
touch "$parser_dir/apparmor_parser"
chmod +x "$parser_dir/apparmor_parser"
sample_profiles='docker-default (enforce)'
actual='docker-default (enforce)'
priv=false
filter=2
result=$(report_docker)
grep -F 'ok    apparmor_parser available' <<< "$result"
grep -F 'ok    docker-default loaded and enforcing' <<< "$result"
grep -F 'ok    example AppArmor: docker-default (enforce)' <<< "$result"
grep -F 'ok    example is not privileged' <<< "$result"
grep -F 'ok    example seccomp filter active' <<< "$result"

# This test tests unreadable labels to ensure missing evidence is reported.
read_privileged() { return 1; }
result=$(report_docker)
grep -F 'skip  cannot read example AppArmor label' <<< "$result"
grep -F 'skip  cannot read example seccomp mode' <<< "$result"
