# Nix hardening: limit who can use the Nix daemon and what a build or flake can change.
#
# The daemon runs as root, so a program that can talk to it can try to attack it.
# trusted-users stays at its default of only root on every host. A trusted user can add
# caches and skip signature checks, which is the same as being root.
# restrict-eval stays off, because it blocks flakes from fetching their inputs.
_: let
  shared = {config, ...}: {
    nix.settings = {
      # ====================================
      # Access to the Nix daemon
      # ====================================
      # Only root and the primary user can run builds and add files to the store.
      # Service accounts lose access, because none of them use Nix. The default is everyone.
      # See: https://nix.dev/manual/nix/2.35/command-ref/conf-file.html#conf-allowed-users
      allowed-users = ["root" config.myConfig.user.name];

      # ====================================
      # Downloads
      # ====================================
      # Only accept packages from a cache if a key in trusted-public-keys signed them.
      # This is the default. It is set here so another module cannot turn it off unnoticed.
      # See: https://nix.dev/manual/nix/2.35/command-ref/conf-file.html#conf-require-sigs
      require-sigs = true;
      # Do not silently apply the Nix settings that a flake asks for, such as extra caches.
      # Nix asks first in a terminal and ignores them elsewhere. This is the default too.
      # See: https://nix.dev/manual/nix/2.35/command-ref/conf-file.html#conf-accept-flake-config
      accept-flake-config = false;
    };
  };
in {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module = {
          imports = [shared];
          nix.settings = {
            # ====================================
            # Builds
            # ====================================
            # Builds cannot see the network or files they did not declare. This is the default.
            # See: https://nix.dev/manual/nix/2.35/command-ref/conf-file.html#conf-sandbox
            sandbox = true;
            # Stop a build when the sandbox does not work, instead of running it without one.
            # This is the NixOS default. Nix itself falls back.
            # See: https://nix.dev/manual/nix/2.35/command-ref/conf-file.html#conf-sandbox-fallback
            sandbox-fallback = false;
          };
        };
      };
      darwin = {
        targets = ["*"];
        # The build sandbox stays off, the nix-darwin default, because builds with many
        # dependencies can fail in the macOS sandbox.
        # See: https://github.com/NixOS/nix/issues/4119
        module = shared;
      };
    }
  ];
}
