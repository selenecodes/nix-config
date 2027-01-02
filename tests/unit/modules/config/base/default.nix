{
  lib,
  self,
  nativeHosts,
}: let
  expectedSubstituters = [
    "https://cache.nixos.org"
    "https://nix-community.cachix.org"
  ];
  expectedKeys = [
    "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
    "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
  ];
  testsForHost = host: {
    # This test tests the experimental features of every host to ensure this flake can be used on each
    # host without extra options.
    testNixCommandAndFlakesAreEnabled = {
      expr = let
        features = host.config.nix.settings.experimental-features;
      in
        if builtins.isString features
        then features == "nix-command flakes"
        else lib.all (feature: lib.elem feature features) ["nix-command" "flakes"];
      expected = true;
    };
    # This test tests the caches of every host to ensure packages from the shared caches are
    # downloaded instead of built.
    testSharedCachesAreConfigured = {
      expr = lib.all (substituter: lib.elem substituter host.config.nix.settings.substituters) expectedSubstituters;
      expected = true;
    };
    # This test tests the trusted signing keys of every host to ensure packages from the shared caches
    # pass the signature check.
    testSharedCacheKeysAreTrusted = {
      expr = lib.all (key: lib.elem key host.config.nix.settings.trusted-public-keys) expectedKeys;
      expected = true;
    };
    # This test tests the Nixpkgs configuration of every host to ensure packages with an unfree
    # license can be installed.
    testUnfreePackagesAreAllowed = {
      expr = host.config.nixpkgs.config.allowUnfree;
      expected = true;
    };
  };
in {
  nixos = lib.mapAttrs (_: testsForHost) (nativeHosts self.nixosConfigurations);
  darwin = lib.mapAttrs (_: testsForHost) (nativeHosts self.darwinConfigurations);
}
