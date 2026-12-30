# nixpkgs has no fapolicyd package at our pin. Build the upstream release
# directly. The NixOS port in Yunor743/security.nix documents the build issues.
{
  lib,
  stdenv,
  fetchFromGitHub,
  autoreconfHook,
  pkg-config,
  file,
  openssl,
  libcap_ng,
  libseccomp,
  lmdb,
  uthash,
  systemd,
  audit,
  linuxHeaders,
  util-linux,
}:
stdenv.mkDerivation {
  pname = "fapolicyd";
  version = "1.5";
  src = fetchFromGitHub {
    owner = "linux-application-whitelisting";
    repo = "fapolicyd";
    rev = "5c2715819639fee0681b8c7a015dc4656a3cf4d7";
    hash = "sha256-pEiSt7BD/jyRrKBQlHZtNwKrZsiUeJq+Bl4Wamc5nOg=";
  };

  # Upstream probes the dynamic loader of bash with readelf and rev.
  nativeBuildInputs = [autoreconfHook pkg-config file util-linux];
  buildInputs = [openssl libcap_ng libseccomp lmdb uthash systemd audit linuxHeaders];
  postPatch = ''
    substituteInPlace src/library/paths.h \
      --replace-fail /usr/share/fapolicyd/ "$out/share/fapolicyd/"
    substituteInPlace src/Makefile.am --replace-fail ' -static' ""
  '';
  configureFlags = ["--without-rpm" "--without-deb" "--disable-shared" "--with-audit"];
  makeFlags = ["sbindir=$(out)/bin"];
  doCheck = true;
  meta = {
    license = lib.licenses.gpl3Plus;
    platforms = lib.platforms.linux;
    mainProgram = "fapolicyd";
  };
}
