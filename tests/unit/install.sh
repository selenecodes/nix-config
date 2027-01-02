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
      if [[ $scenario == refuses_partition_instead_of_disk ]]; then echo 'part 1'
      elif [[ $scenario == refuses_disk_that_changed_after_choosing && -e $tmp/checked ]]; then echo 'disk 2'
      else echo 'disk 1'; fi
      # Only the first answer is the disk that was chosen.
      : > "$tmp/checked" ;;
    *'-nro MOUNTPOINTS'*) if [[ $scenario == refuses_mounted_disk ]]; then echo /iso; fi ;;
    *PKNAME,PARTLABEL*)
      echo "/dev/$disk boot"
      if [[ $scenario == refuses_duplicate_partition_label ]]; then echo '/dev/sdz boot'; fi ;;
    *) echo "$disk 1T test" ;;
  esac
}
findmnt() { if [[ $scenario == refuses_busy_mount_point ]]; then echo "$tmp/mnt"; fi; }
mount() { echo "$*" >> "$tmp/mounted"; }
umount() { echo "$*" > "$tmp/unmounted"; }
mountpoint() {
  case "$*" in
    *installer-keys) [[ -e $tmp/mounted ]] ;;
    *) [[ $scenario != stops_when_new_disk_is_not_mounted ]] ;;
  esac
}
nix() {
  case "$*" in
    build*) [[ $scenario != refuses_to_start_without_network ]] && echo "$tmp" ;;
    *toplevel*) [[ $scenario != refuses_configuration_that_does_not_evaluate ]] ;;
    *citrix*) if [[ $scenario == refuses_laptop_with_vendor_packages_enabled ]]; then echo true; else echo false; fi ;;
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
age-keygen() { if [[ $scenario == refuses_age_key_of_other_host ]]; then echo age1other; else echo "age1$host"; fi; }
mkpasswd() { echo "hash of $(cat)"; }
nixos-generate-config() { echo '{ detected = true; }'; }
disko() {
  echo "$*" >> "$tmp/erased"
  # The first attempt fails, like with two different passphrases.
  if [[ $scenario == *passphrase* && $(grep -c . "$tmp/erased") == 1 ]]; then return 1; fi
  mkdir -p "$tmp/mnt/persist" "$tmp/mnt/home"
}
nixos-install() {
  echo "$*" >> "$tmp/installed"
  # Everything the installation needs is already there.
  [[ -s $tmp/mnt/persist/passwords/test && -s $tmp/mnt/home/test/.config/sops/age/keys.txt ]] || exit 9
  # The first attempt fails, like with a bad network.
  [[ $scenario != retries_failed_installation || $(grep -c . "$tmp/installed") -gt 1 ]]
}
nixos-enter() { echo 1000; }
chown() { echo "$*" > "$tmp/owner"; }

checks_before_erasing=(
  # This test tests a computer where something is mounted on /mnt to ensure the installer does not
  # write into another system.
  refuses_busy_mount_point
  # This test tests the answer that files are not saved yet to ensure nothing is erased before
  # someone has a copy.
  stops_when_files_are_not_saved
  # This test tests a folder without the age key of the host to ensure the new system can decrypt
  # its secrets.
  refuses_missing_age_key
  # This test tests a key file that does not contain a private key to ensure a public key is not
  # installed by mistake.
  refuses_invalid_age_key
  # This test tests a valid age key that does not match .sops.yaml to ensure the new system can
  # decrypt its secrets.
  refuses_age_key_of_other_host
  # This test tests a certificate file without its private key to ensure a file that cannot work is
  # found before the disk is erased.
  refuses_certificate_without_private_key
  # This test tests a missing certificate and the answer not to continue to ensure the installer
  # respects that answer.
  stops_when_missing_certificate_is_not_accepted
  # This test tests a failing download of the tools to ensure the installer does not erase a disk
  # that it cannot fill.
  refuses_to_start_without_network
  # This test tests a configuration that does not evaluate to ensure a mistake in it is found before
  # the disk is erased.
  refuses_configuration_that_does_not_evaluate
  # This test tests a laptop configuration where Citrix stays on to ensure a package that needs a
  # manual download does not stop the installation halfway.
  refuses_laptop_with_vendor_packages_enabled
  # This test tests a partition as the chosen disk to ensure only a whole disk is accepted.
  refuses_partition_instead_of_disk
  # This test tests a disk that is in use to ensure the installer does not erase the USB stick that
  # it runs from.
  refuses_mounted_disk
  # This test tests another disk that already has a partition with the same label to ensure the new
  # system cannot mount the wrong disk.
  refuses_duplicate_partition_label
  # This test tests the answer y where the name of the disk is needed to ensure erasing a disk takes
  # more than a quick confirmation.
  stops_when_disk_name_is_not_repeated
  # This test tests a disk that is replaced after it was chosen to ensure the installer does not
  # erase another disk with the same name.
  refuses_disk_that_changed_after_choosing
)
other_scenarios=(
  # This test tests a formatted disk that is not mounted to ensure the system is not installed in
  # the memory of the installer.
  stops_when_new_disk_is_not_mounted
  # This test tests a failed format and the answer not to try again to ensure the installer does not
  # continue without a disk.
  stops_when_passphrase_retry_is_declined
  # This test tests a normal installation on gayming to ensure every file is in the right place,
  # private and owned by the user.
  installs_on_gayming
  # This test tests a normal installation on the laptop to ensure Citrix and DisplayLink are turned
  # off until their files are downloaded.
  installs_on_laptop_without_vendor_packages
  # This test tests keys on a partition instead of in a folder to ensure the stick is mounted
  # read-only and released afterwards.
  reads_keys_from_usb_partition
  # This test tests an installation that fails once to ensure a network problem does not mean
  # starting over.
  retries_failed_installation
  # This test tests two different passwords and an empty one to ensure the installer asks again and
  # uses the password that was repeated correctly.
  asks_again_after_invalid_passwords
  # This test tests a format that fails once, like with two different passphrases to ensure the
  # installer formats again instead of stopping.
  retries_after_failed_disk_passphrase
)
for scenario in "${checks_before_erasing[@]}" "${other_scenarios[@]}"; do
  echo "installer test: $scenario"
  rm -rf "${tmp:?}"/{mnt,repo,keys,checked,erased,installed,owner,mounted,unmounted,sys}
  disk=nvme0n1 host=gayming directory=gayming
  if [[ $scenario == installs_on_laptop_without_vendor_packages || $scenario == refuses_laptop_with_vendor_packages_enabled ]]; then host=rwslaptop directory=work-laptop; fi

  # A small repository with only the files that the installer reads.
  mkdir -p "$tmp"/{sys,keys,mnt} "$tmp/repo/modules/hosts/$directory"
  touch "$tmp/repo/flake.nix"
  printf 'keys:\n  - &%s age1%s\n' gayming gayming rwslaptop rwslaptop > "$tmp/repo/.sops.yaml"
  cp modules/hosts/work-laptop/default.nix "$tmp/repo/modules/hosts/$directory/default.nix"
  # shellcheck disable=SC2016
  sed -e '/^\[\[ \$EUID /d' -e "s|/run/nixos-installer|$tmp/nixos-installer|g; s|/sys/firmware/efi|$tmp/sys|g; s|/mnt|$tmp/mnt|g" \
    install.sh > "$tmp/repo/install.sh"
  if [[ $scenario != refuses_missing_age_key ]]; then printf 'AGE-SECRET-KEY-1%058d\n' 0 > "$tmp/keys/$host.txt"; fi
  if [[ $scenario == refuses_invalid_age_key ]]; then echo age1public > "$tmp/keys/$host.txt"; fi
  cert="$tmp/keys/git-rws-nl-mtls.pem"
  if [[ $scenario != stops_when_missing_certificate_is_not_accepted ]]; then printf 'BEGIN CERTIFICATE\nBEGIN PRIVATE KEY\n' > "$cert"; fi
  if [[ $scenario == refuses_certificate_without_private_key ]]; then echo 'BEGIN CERTIFICATE' > "$cert"; fi

  saved=y keys="$tmp/keys" name=$disk retry=''
  if [[ $scenario == stops_when_files_are_not_saved ]]; then saved=n; fi
  if [[ $scenario == stops_when_disk_name_is_not_repeated ]]; then name=y; fi
  if [[ $scenario == retries_failed_installation || $scenario == retries_after_failed_disk_passphrase ]]; then retry=y; fi
  if [[ $scenario == reads_keys_from_usb_partition ]]; then
    keys=sdb1
    rm -rf "$tmp/nixos-installer-keys"
    cp -r "$tmp/keys" "$tmp/nixos-installer-keys"
  fi
  password=(secret secret)
  if [[ $scenario == asks_again_after_invalid_passwords ]]; then password=(secret other '' '' secret secret); fi
  answers=("$host" "$saved" "$keys")
  if [[ $scenario == stops_when_missing_certificate_is_not_accepted ]]; then answers+=(n); fi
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
    installs_on_gayming | installs_on_laptop_without_vendor_packages | reads_keys_from_usb_partition | retries_failed_installation | asks_again_after_invalid_passwords | retries_after_failed_disk_passphrase)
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
      if [[ $scenario == installs_on_laptop_without_vendor_packages ]]; then
        [[ $(grep -cE '(citrix|displaylink)\.enable = false;' "$home/nix-config/modules/hosts/$directory/default.nix") == 2 ]] ||
          fail "Citrix or DisplayLink is still on"
      fi
      if [[ $scenario == reads_keys_from_usb_partition ]]; then
        grep -q -- '-o ro /dev/sdb1' "$tmp/mounted" || fail "stick is writable"
        [[ -e $tmp/unmounted ]] || fail "stick is still mounted"
      fi ;;
    stops_when_new_disk_is_not_mounted | stops_when_passphrase_retry_is_declined) [[ $status != 0 && -e $tmp/erased && ! -e $tmp/installed ]] || fail "installed without disks" ;;
    *) [[ ! -e $tmp/erased && ! -e $tmp/installed ]] || fail "erased the disk" ;;
  esac
  # Nothing private stays behind in memory.
  ! compgen -G "$tmp/nixos-installer.*" > /dev/null || fail "left private files behind"
done
