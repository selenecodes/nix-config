_: {
  repository.features = [
    {
      nixos = {
        targets = ["gayming"];
        module = {pkgs, ...}: {
          environment.systemPackages = [
            # Krisp checks the signature of the Discord binary and refuses to load if Nix patched it.
            # The FHS environment runs the original binary. It is the default, but Krisp needs it, so
            # set it here too. For the same reason, do not add mods that change Discord.
            # See: https://github.com/NixOS/nixpkgs/pull/544831
            (pkgs.discord.override {useFHSEnv = true;})
          ];
        };
      };
      # Not on macOS: Krisp and screen sharing did not work there, so Discord is installed manually.
    }
  ];
}
