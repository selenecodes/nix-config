#!/usr/bin/env bash
# Exercise the real wrapper in a private filesystem with a fake Disko executable.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp"/{bin,mnt,run,dev/disk/by-id,modules/hosts/{gayming,work-laptop}}
for tool in bash awk grep tar sed cp install ls mkdir rm rmdir mktemp dirname cat; do
  ln -s "$(command -v "$tool")" "$tmp/bin/$tool"
done
cp .sops.yaml "$tmp/"
cp modules/hosts/work-laptop/default.nix "$tmp/modules/hosts/work-laptop/"
ln -s /dev/null "$tmp/dev/disk/by-id/nvme-test"
ln -s /dev/null "$tmp/dev/disk/by-id/ata-test"
printf 'VARIANT_ID=installer\n' > "$tmp/os-release"
# shellcheck disable=SC2016
sed -e 's@^cd .*@cd "$tmp"@; /^\[\[ \$EUID /d; /^\[\[ -t 0 /d' \
  -e "s|/etc/os-release|$tmp/os-release|g; s|/dev/disk|$tmp/dev/disk|g; s|/dev/mapper|$tmp/dev/mapper|g; s|/mnt|$tmp/mnt|g; s|/run|$tmp/run|g" install.sh > "$tmp/install"
cat > "$tmp/bin/disko-destroy-format-mount" <<'SH'
#!/usr/bin/env bash
[[ $1 == --yes-wipe-all-disks ]] || exit 1
echo formatted > "$tmp/format"
SH
chmod +x "$tmp/bin/disko-destroy-format-mount"
export tmp
git() { printf '%s\0' modules; }
age-keygen() { cat "$2"; }
findmnt() { echo tmpfs; }
mountpoint() { [[ -f $tmp/format ]]; }
cryptsetup() { return 1; }
mkpasswd() { cat; }
sync() { :; }
nixos-install() { echo "$*" > "$tmp/installed"; }
nix() {
  [[ $scenario != offline ]] || return 1
  if [[ $1 == build ]]; then echo "$tmp"; echo built > "$tmp/built"; fi
}
lsblk() {
  case "$2" in
    SERIAL) echo ABC ;;
    DISK-SEQ) echo 1 ;;
    TYPE,DISK-SEQ)
      if [[ $scenario == partition ]]; then echo 'part 1'
      elif [[ $scenario == replaced && -e $tmp/built ]]; then echo 'disk 2'
      else echo 'disk 1'; fi ;;
    MOUNTPOINTS)
      if [[ $scenario == swap ]]; then echo '[SWAP]'; fi
      if [[ $scenario == mounted || ( $scenario == late_mount && -e $tmp/built ) ]]; then echo /boot; fi ;;
    TYPE) echo disk; if [[ $scenario == mapped ]]; then echo crypt; fi ;;
    *) echo fixture ;;
  esac
}
for scenario in missing_key wrong_key partition mounted swap mapped offline late_mount replaced cancelled preflight sata nvme; do
  echo "installer test: $scenario"
  rm -f "$tmp"/{key,built,format,installed}
  rm -rf "${tmp:?}/mnt"
  mkdir "$tmp/mnt"
  host=gayming id=nvme-test mode=--erase
  if [[ $scenario == sata ]]; then host=rwslaptop id=ata-test; fi
  if [[ $scenario == preflight ]]; then mode=''; fi
  if [[ $scenario != missing_key ]]; then awk -v a="&$host" '$2==a {print $3}' .sops.yaml > "$tmp/key"; fi
  if [[ $scenario == wrong_key ]]; then echo invalid > "$tmp/key"; fi
  answer="ERASE $host ABC"
  if [[ $scenario == cancelled ]]; then answer="ERASE ABC"; fi
  set +e
  # shellcheck disable=SC1091
  (set -e; PATH="$tmp/bin"; source "$tmp/install" "$host" "$tmp/dev/disk/by-id/$id" "$tmp/key" ${mode:+"$mode"}) \
    <<< $'testpassphrase16\ntestpassphrase16\nlogin-password16\nlogin-password16\n'"$answer" > "$tmp/log" 2>&1
  status=$?
  set -e
  case "$scenario" in
    sata|nvme)
      [[ $status == 0 && -e $tmp/format ]] || { cat "$tmp/log"; exit 1; }
      grep -Fq "#$host" "$tmp/installed"
      if [[ $scenario == sata ]]; then
        grep -q 'citrix.enable = false' "$tmp/mnt/etc/nixos/nix-config/modules/hosts/work-laptop/default.nix"
      else
        grep -q 'host = "gayming"' "$tmp/mnt/persist/etc/nixos/nix-config/modules/hosts/gayming/hardware-configuration.nix"
      fi ;;
    preflight) [[ $status == 0 && -e $tmp/built && ! -e $tmp/format ]] || { cat "$tmp/log"; exit 1; } ;;
    cancelled|late_mount|replaced) [[ $status != 0 && -e $tmp/built && ! -e $tmp/format ]] ;;
    *) [[ $status != 0 && ! -e $tmp/format ]] ;;
  esac
  [[ ! -e $tmp/run/$host-reset ]]
done
