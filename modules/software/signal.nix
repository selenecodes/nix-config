let
  packageModule = {pkgs, ...}: {environment.systemPackages = [pkgs.signal-desktop];};
in
  _: {
    repository.features = [
      {
        nixos = {
          targets = ["*"];
          module = {lib, ...}: {
            imports = [packageModule];
            # Install the bundled executable before any optional app sandbox.
            nixpkgs.overlays = lib.mkBefore [
              (_: prev: {
                signal-desktop = import ../../lib/signal-desktop.nix prev.signal-desktop;
              })
            ];
          };
        };
        darwin = {
          targets = ["*"];
          module = packageModule;
        };
      }
    ];
  }
