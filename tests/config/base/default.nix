{
  lib,
  forHosts,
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
    # This test tests Nix feature flags to ensure the documented flake commands work after
    # activation.
    testNixEnablesFlakesAndCommandInterface = {
      expr = let
        features = host.config.nix.settings.experimental-features;
      in
        if builtins.isString features
        then features == "nix-command flakes"
        else lib.all (feature: lib.elem feature features) ["nix-command" "flakes"];
      expected = true;
    };
    # This test tests default substituters to ensure all hosts can reuse community builds.
    testNixIncludesSharedCaches = {
      expr = lib.all (substituter: lib.elem substituter host.config.nix.settings.substituters) expectedSubstituters;
      expected = true;
    };
    # This test tests cache key installation to ensure shared cache signatures can be verified.
    testNixTrustsSharedCacheKeys = {
      expr = lib.all (key: lib.elem key host.config.nix.settings.trusted-public-keys) expectedKeys;
      expected = true;
    };
    # This test tests package licensing policy to ensure proprietary desktop tools can evaluate.
    testHostsPermitUnfreePackages = {
      expr = host.config.nixpkgs.config.allowUnfree;
      expected = true;
    };
  };
in
  forHosts "all" ({host, ...}: testsForHost host)
