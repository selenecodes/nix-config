# nixpkgs builds the complete Linux app with electron-builder, then installs
# only its resources and a launcher for shared Electron. Keep the app's own
# ELF so AppArmor can distinguish Signal from other Electron processes.
signal:
signal.overrideAttrs (old: {
  # Electron already has Nix store RPATHs, including libraries opened with
  # dlopen (PipeWire, libsecret and others). Do not shrink them a second time.
  dontPatchELF = true;
  postInstall =
    (old.postInstall or "")
    + ''
      app="$out/lib/signal-desktop"
      mkdir -p "$app"
      # Use the resources installed by nixpkgs after it moved the polkit files.
      mv "$out/share/signal-desktop" "$app/resources"
      for entry in dist/*-unpacked/*; do
        if [ "$(basename "$entry")" != resources ]; then
          cp -a "$entry" "$app/"
        fi
      done
      test -s "$app/resources/app.asar"
      test -x "$app/signal-desktop"
      readelf -h "$app/signal-desktop" >/dev/null
      ln -sfn ../lib/signal-desktop/signal-desktop "$out/bin/signal-desktop"
    '';
})
