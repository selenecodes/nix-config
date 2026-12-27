#!/usr/bin/env bash
# The preprocessor expands executable paths before apparmor_parser sees them.
# Teach both it and the tunables about the store and setuid wrappers.
set -eu
sed -i '/"arch": *{},/a\        "nixos": {},' pkg/tasks/os.go
sed -i 's/case "arch", "opensuse":/case "arch", "opensuse", "nixos":/' cmd/prebuild/configure.go
cp dists/ignore.d/arch.conf dists/ignore.d/nixos.conf
printf '\napparmor.d/groups/pacman\n' >> dists/ignore.d/nixos.conf
sed -i 's/tasks.Distribution == "arch" ||/tasks.Distribution == "nixos" || tasks.Distribution == "arch" ||/' pkg/builder/userspace.go

sed -i '
  s|"/{,usr/}bin"}|"/{,usr/}bin", "/nix/store/*/bin", "/run/wrappers/wrappers.*"}|
  s|"/{,usr/}{,s}bin"}|"/{,usr/}{,s}bin", "/nix/store/*/{,s}bin", "/run/wrappers/wrappers.*"}|
  s|"/{,usr/}lib{,exec,32,64}"}|"/{,usr/}lib{,exec,32,64}", "/nix/store/*/lib{,exec,32,64}"}|
' pkg/aa/apparmor.go pkg/builder/userspace.go
sed -i '
  /^@{bin}=/s|$| /nix/store/*/bin /run/wrappers/wrappers.*|
  /^@{lib}=/s|$| /nix/store/*/lib{,exec,32,64}|
  /^@{sbin}=/d
  /^@{bin}=/a@{sbin}=/{,usr/}{,s}bin /nix/store/*/{,s}bin /run/wrappers/wrappers.*
' apparmor.d/tunables/multiarch.d/system
