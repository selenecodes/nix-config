{
  lib,
  self,
  nativeHosts,
}: {
  # This test tests the final caches, signing keys and trusted users of each NixOS host to ensure no
  # module, including one from a flake input, adds a cache or a trusted user unnoticed.
  testNixosHostsTrustOnlyKnownCaches = {
    expr =
      lib.mapAttrs (_: host: let
        inherit (host.config.nix) settings;
        sorted = values: lib.naturalSort (lib.unique values);
      in {
        # NixOS adds cache.nixos.org a second time, with a trailing slash.
        substituters = sorted (map (lib.removeSuffix "/") (settings.substituters ++ settings.extra-substituters or []));
        keys = sorted (settings.trusted-public-keys ++ settings.extra-trusted-public-keys or []);
        users = sorted (settings.trusted-users ++ settings.extra-trusted-users or []);
        optional = settings.trusted-substituters or [] ++ settings.extra-trusted-substituters or [];
        signatures = settings.require-sigs;
      })
      (nativeHosts self.nixosConfigurations);
    expected = lib.mapAttrs (_: _: {
      substituters = ["https://cache.nixos-cuda.org" "https://cache.nixos.org" "https://nix-community.cachix.org"];
      keys = [
        "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M="
        "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
        "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      ];
      users = ["root"];
      optional = [];
      signatures = true;
    }) (nativeHosts self.nixosConfigurations);
  };
  # This test tests the Nix settings that gayming adds to the shared ones to ensure merging keeps its
  # CUDA cache, the key of that cache and automatic store optimisation.
  testGaymingKeepsCudaCacheAndStoreOptimisation = {
    expr = let
      settings = self.nixosConfigurations.gayming.config.nix.settings;
    in
      settings.auto-optimise-store
      && lib.elem "https://cache.nixos-cuda.org" settings.substituters
      && lib.elem "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M=" settings.trusted-public-keys;
    expected = true;
  };
}
