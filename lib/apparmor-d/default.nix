# Same upstream collection as Yunor743/security.nix at b8aaaa877a52.
# No external Nix code is imported. Build the upstream preprocessor and
# keep its include tree separate from the desktop policies in nixpkgs.
{
  lib,
  buildGoModule,
  fetchFromGitHub,
  apparmor-profiles,
}:
buildGoModule {
  pname = "apparmor-d";
  version = "0-unstable-2026-11-23";
  src = fetchFromGitHub {
    owner = "roddhjav";
    repo = "apparmor.d";
    rev = "4c4fec70fcd19307a871b3ecc7f117a9ad989c9f";
    hash = "sha256-ghkY/jstSYSYxxOkgd2Cub2MZIFfpJj4vCgJDIe0jYU=";
  };
  vendorHash = "sha256-aGqnmqCnp3uhbO93P2iFU5BEQMZAFnWfnwpGUM9pF/0=";
  subPackages = ["cmd/prebuild"];
  postPatch = "bash ${./prepare.sh}";

  installPhase = ''
    runHook preInstall
    DISTRIBUTION=nixos "$GOPATH/bin/prebuild" --buildir .build --abi 4 --version 4.1
    mkdir -p "$out"
    cp -r ${apparmor-profiles}/etc/apparmor.d/{abi,abstractions,tunables} "$out/"
    chmod -R u+w "$out"
    cp -r .build/apparmor.d/. "$out/"
    for base in base base-strict; do
      mkdir -p "$out/abstractions/$base.d"
      cat > "$out/abstractions/$base.d/nix-store" <<'RULES'
    /nix/store/{,**} r,
    /nix/store/*/{bin,sbin,lib,lib32,lib64,libexec}/** mr,
    RULES
    done
    cd "$out"
    find groups profiles-* -type f -printf '%f\t%p\n' | sort > index
    runHook postInstall
  '';
  meta = {
    homepage = "https://github.com/roddhjav/apparmor.d";
    license = lib.licenses.gpl2Only;
    platforms = lib.platforms.linux;
  };
}
