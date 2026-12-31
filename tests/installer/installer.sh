#!/usr/bin/env bash
# Runs install.sh with private directories and pretend disk tools. No real disk is touched.
set -euo pipefail
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
mkdir "$tmp/bin"
# Only these real programs are on PATH, so a forgotten disk tool fails instead of running.
for tool in awk cat chmod cp dirname grep install mkdir mktemp rm sed; do
  ln -s "$(command -v "$tool")" "$tmp/bin/$tool"
done

lsblk() {
  case "$*" in
    *DISK-SEQ*)
      if [[ $scenario == partition ]]; then echo 'part 1'
      elif [[ $scenario == replaced && -e $tmp/checked ]]; then echo 'disk 2'
      else echo 'disk 1'; fi
      # Only the first answer is the disk that was chosen.
      : > "$tmp/checked" ;;
    *'-nro MOUNTPOINTS'*) if [[ $scenario == mounted ]]; then echo /iso; fi ;;
    *PKNAME,PARTLABEL*)
      echo "/dev/$disk boot"
      if [[ $scenario == same_label ]]; then echo '/dev/sdz boot'; fi ;;
    *) echo "$disk 1T test" ;;
  esac
}
findmnt() { if [[ $scenario == busy_mnt ]]; then echo "$tmp/mnt"; fi; }
mount() { echo "$*" >> "$tmp/mounted"; }
umount() { echo "$*" > "$tmp/unmounted"; }
mountpoint() {
  case "$*" in
    *installer-keys) [[ -e $tmp/mounted ]] ;;
    *) [[ $scenario != not_mounted ]] ;;
  esac
}
nix() {
  case "$*" in
    build*) [[ $scenario != offline ]] && echo "$tmp" ;;
    *toplevel*) [[ $scenario != bad_config ]] ;;
    *citrix*) if [[ $scenario == vendor_on ]]; then echo true; else echo false; fi ;;
    *hashedPasswordFile) echo /persist/passwords/test ;;
    *user.name) echo test ;;
    *.home) echo /home/test ;;
    *keyFile) echo /home/test/.config/sops/age/keys.txt ;;
    *) return 1 ;;
  esac
}
git() { :; }
sync() { :; }
alejandra() { :; }
deadnix() { :; }
age-keygen() { if [[ $scenario == other_key ]]; then echo age1other; else echo "age1$host"; fi; }
mkpasswd() { echo "hash of $(cat)"; }
nixos-generate-config() { echo '{ detected = true; }'; }
disko() {
  echo "$*" >> "$tmp/erased"
  # The first attempt fails, like with two different passphrases.
  if [[ $scenario == passphrase* && $(grep -c . "$tmp/erased") == 1 ]]; then return 1; fi
  mkdir -p "$tmp/mnt/persist" "$tmp/mnt/home"
}
nixos-install() {
  echo "$*" >> "$tmp/installed"
  # Everything the installation needs is already there.
  [[ -s $tmp/mnt/persist/passwords/test && -s $tmp/mnt/home/test/.config/sops/age/keys.txt ]] || exit 9
  # The first attempt fails, like with a bad network.
  [[ $scenario != retry || $(grep -c . "$tmp/installed") -gt 1 ]]
}
nixos-enter() { echo 1000; }
chown() { echo "$*" > "$tmp/owner"; }

run_installer_case() {
  local scenario=$1
  shift
  echo "installer test: $scenario"
  rm -rf "${tmp:?}"/{mnt,repo,keys,checked,erased,installed,owner,mounted,unmounted,sys}
  disk=nvme0n1 host=gayming directory=gayming
  if [[ $scenario == laptop || $scenario == vendor_on ]]; then host=rwslaptop directory=work-laptop; fi

  # A small repository with only the files that the installer reads.
  mkdir -p "$tmp"/{sys,keys,mnt} "$tmp/repo/modules/hosts/$directory"
  touch "$tmp/repo/flake.nix"
  printf 'keys:\n  - &%s age1%s\n' gayming gayming rwslaptop rwslaptop > "$tmp/repo/.sops.yaml"
  cp modules/hosts/work-laptop/default.nix "$tmp/repo/modules/hosts/$directory/default.nix"
  # shellcheck disable=SC2016
  sed -e '/^\[\[ \$EUID /d' -e "s|/run/nixos-installer|$tmp/nixos-installer|g; s|/sys/firmware/efi|$tmp/sys|g; s|/mnt|$tmp/mnt|g" \
    install.sh > "$tmp/repo/install.sh"
  if [[ $scenario != missing_key ]]; then printf 'AGE-SECRET-KEY-1%058d\n' 0 > "$tmp/keys/$host.txt"; fi
  if [[ $scenario == invalid_key ]]; then echo age1public > "$tmp/keys/$host.txt"; fi
  cert="$tmp/keys/git-rws-nl-mtls.pem"
  if [[ $scenario != no_cert ]]; then printf 'BEGIN CERTIFICATE\nBEGIN PRIVATE KEY\n' > "$cert"; fi
  if [[ $scenario == bad_cert ]]; then echo 'BEGIN CERTIFICATE' > "$cert"; fi

  saved=y keys="$tmp/keys" name=$disk retry=''
  if [[ $scenario == not_saved ]]; then saved=n; fi
  if [[ $scenario == wrong_name ]]; then name=y; fi
  if [[ $scenario == retry || $scenario == passphrase ]]; then retry=y; fi
  if [[ $scenario == usb_partition ]]; then
    keys=sdb1
    rm -rf "$tmp/nixos-installer-keys"
    cp -r "$tmp/keys" "$tmp/nixos-installer-keys"
  fi
  password=(secret secret)
  if [[ $scenario == wrong_password ]]; then password=(secret other '' '' secret secret); fi
  answers=("$host" "$saved" "$keys")
  if [[ $scenario == no_cert ]]; then answers+=(n); fi
  answers+=("${password[@]}" "$disk" "$name")
  if [[ $retry ]]; then answers+=("$retry"); fi
  answers+=(n)

  set +e
  # shellcheck disable=SC1091
  (set -e; PATH="$tmp/bin"; source "$tmp/repo/install.sh") < <(printf '%s\n' "${answers[@]}") > "$tmp/log" 2>&1
  status=$?
  set -e
  fail() { echo "failed: $*"; cat "$tmp/log"; exit 1; }

  case "$scenario" in
    success|laptop|usb_partition|retry|wrong_password|passphrase)
      [[ $status == 0 ]] || fail "exit code $status"
      grep -q -- "--argstr device /dev/$disk .*/lib/disks/ephemeral-root.nix" "$tmp/erased" || fail "wrong disk"
      home="$tmp/mnt/home/test"
      [[ $(<"$tmp/mnt/persist/passwords/test") == 'hash of secret' ]] || fail "wrong password"
      cmp "$tmp/keys/$host.txt" "$home/.config/sops/age/keys.txt" || fail "wrong age key"
      cmp "$cert" "$home/certs/gitlab-at-rws-nl/git-rws-nl-mtls.pem" || fail "wrong certificate"
      [[ $(<"$tmp/owner") == "-R 1000:1000 $home" ]] || fail "wrong owner"
      hardware="$home/nix-config/modules/hosts/$directory/hardware-configuration.nix"
      for text in 'detected = true' lib/disks/ephemeral-root-mounts.nix 'impermanence.enable = true' "configurations.$host.module"; do
        grep -qF -- "$text" "$hardware" || fail "no '$text' in the hardware configuration"
      done
      [[ $(stat -c %a "$home/.config/sops/age/keys.txt") == 600 ]] || fail "others can read the age key"
      ! grep -q secret "$tmp/log" || fail "the password is on the screen"
      [[ ! -e $tmp/repo/modules/hosts/$directory/hardware-configuration.nix ]] || fail "changed the original clone"
      if [[ $scenario == laptop ]]; then
        [[ $(grep -cE '(citrix|displaylink)\.enable = false;' "$home/nix-config/modules/hosts/$directory/default.nix") == 2 ]] ||
          fail "Citrix or DisplayLink is still on"
      fi
      if [[ $scenario == usb_partition ]]; then
        grep -q -- '-o ro /dev/sdb1' "$tmp/mounted" || fail "stick is writable"
        [[ -e $tmp/unmounted ]] || fail "stick is still mounted"
      fi ;;
    not_mounted | passphrase_stop) [[ $status != 0 && -e $tmp/erased && ! -e $tmp/installed ]] || fail "installed without disks" ;;
    *) [[ ! -e $tmp/erased && ! -e $tmp/installed ]] || fail "erased the disk" ;;
  esac
  # Nothing private stays behind in memory.
  ! compgen -G "$tmp/nixos-installer.*" > /dev/null || fail "left private files behind"
}

# This test tests busy mnt handling to ensure existing mounts are protected.
run_installer_case busy_mnt

# This test tests not saved handling to ensure backup refusal stops erasure.
run_installer_case not_saved

# This test tests missing key handling to ensure the host retains its age identity.
run_installer_case missing_key

# This test tests invalid key handling to ensure public keys cannot replace secret keys.
run_installer_case invalid_key

# This test tests other key handling to ensure another host cannot supply credentials.
run_installer_case other_key

# This test tests bad cert handling to ensure incomplete PEM files are rejected.
run_installer_case bad_cert

# This test tests no cert handling to ensure missing client certificates stop installation.
run_installer_case no_cert

# This test tests offline handling to ensure unavailable dependencies leave the disk intact.
run_installer_case offline

# This test tests bad config handling to ensure a broken system is rejected before erasure.
run_installer_case bad_config

# This test tests vendor on handling to ensure proprietary downloads cannot stall setup.
run_installer_case vendor_on

# This test tests partition handling to ensure the target is a whole disk.
run_installer_case partition

# This test tests mounted handling to ensure active filesystems remain intact.
run_installer_case mounted

# This test tests same label handling to ensure partition labels remain unambiguous.
run_installer_case same_label

# This test tests wrong name handling to ensure confirmation names the exact device.
run_installer_case wrong_name

# This test tests replaced handling to ensure disk replacement invalidates confirmation.
run_installer_case replaced

# This test tests not mounted handling to ensure installation requires the target mounts.
run_installer_case not_mounted

# This test tests passphrase stop handling to ensure declining a retry prevents installation.
run_installer_case passphrase_stop

# This test tests success handling to ensure the encrypted desktop receives its credentials.
run_installer_case success

# This test tests laptop handling to ensure the work laptop starts without vendor downloads.
run_installer_case laptop

# This test tests usb partition handling to ensure removable keys are mounted read-only.
run_installer_case usb_partition

# This test tests retry handling to ensure transient failures can recover.
run_installer_case retry

# This test tests wrong password handling to ensure mismatched passwords prompt again.
run_installer_case wrong_password

# This test tests passphrase handling to ensure a failed LUKS setup permits another attempt.
run_installer_case passphrase
