let
  # nixpkgs has no Claude Desktop. Repackage Anthropic's official Linux beta
  # (.deb from their apt repo). It doesn't self-update on Linux: bump `version`
  # and `hash` from
  # https://downloads.claude.ai/claude-desktop/apt/stable/dists/stable/main/binary-amd64/Packages
  claudeDesktop = {
    lib,
    stdenv,
    fetchurl,
    dpkg,
    autoPatchelfHook,
    makeWrapper,
    wrapGAppsHook3,
    alsa-lib,
    at-spi2-atk,
    cups,
    gtk3,
    libdrm,
    libgbm,
    libnotify,
    libsecret,
    libxkbcommon,
    nss,
    systemd,
    xdg-utils,
    libxdamage,
    libxtst,
    libxkbfile,
    libseccomp,
    libcap_ng,
    pipewire,
    libGL,
  }:
    stdenv.mkDerivation rec {
      pname = "claude-desktop";
      version = "19.56994.1";
      src = fetchurl {
        url = "https://downloads.claude.ai/claude-desktop/apt/stable/pool/main/c/claude-desktop/claude-desktop_${version}_amd64.deb";
        hash = "sha256-biHfmGlmntU1hb8sbRbouNjwel6ybSWfK9OySQ/oh7A=";
      };
      nativeBuildInputs = [dpkg autoPatchelfHook makeWrapper wrapGAppsHook3];
      buildInputs = [
        alsa-lib
        at-spi2-atk
        cups
        gtk3
        libdrm
        libgbm
        libnotify
        libsecret
        libxkbcommon
        nss
        libxdamage
        libxtst
        libxkbfile
        # virtiofsd (Cowork VM) and the native binding.
        libseccomp
        libcap_ng
        pipewire
      ];
      # Chromium dlopens libudev and libEGL at runtime.
      runtimeDependencies = [(lib.getLib systemd) libGL];
      dontWrapGApps = true;
      # chrome-sandbox is setuid in the .deb; the sandbox forbids that.
      unpackPhase = "dpkg-deb --fsys-tarfile $src | tar -x --no-same-permissions --no-same-owner";
      installPhase = ''
        runHook preInstall
        mkdir -p $out/bin
        cp -r usr/lib usr/share $out/
        runHook postInstall
      '';
      # gappsWrapperArgs is only filled in during preFixup.
      postFixup = ''
        makeWrapper $out/lib/claude-desktop/claude-desktop $out/bin/claude-desktop \
          "''${gappsWrapperArgs[@]}" \
          --prefix PATH : ${lib.makeBinPath [xdg-utils]} \
          --add-flags "\''${NIXOS_OZONE_WL:+\''${WAYLAND_DISPLAY:+--ozone-platform-hint=auto --enable-wayland-ime}}"
      '';
      meta = {
        description = "Desktop application for Claude.ai (official Linux beta)";
        homepage = "https://claude.com/download";
        license = lib.licenses.unfree;
        sourceProvenance = [lib.sourceTypes.binaryNativeCode];
        platforms = ["x86_64-linux"];
        mainProgram = "claude-desktop";
      };
    };
in {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module = {pkgs, ...}: {
          environment.systemPackages = [(pkgs.callPackage claudeDesktop {})];
        };
      };
    }
  ];
}
