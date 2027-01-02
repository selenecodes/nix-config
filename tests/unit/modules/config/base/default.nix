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
    testExperimentalFeatures = {
      expr = let
        features = host.config.nix.settings.experimental-features;
      in
        if builtins.isString features
        then features == "nix-command flakes"
        else lib.all (feature: lib.elem feature features) ["nix-command" "flakes"];
      expected = true;
    };
    testCommonSubstituters = {
      expr = lib.all (substituter: lib.elem substituter host.config.nix.settings.substituters) expectedSubstituters;
      expected = true;
    };
    testCommonKeys = {
      expr = lib.all (key: lib.elem key host.config.nix.settings.trusted-public-keys) expectedKeys;
      expected = true;
    };
    testAllowUnfree = {
      expr = host.config.nixpkgs.config.allowUnfree;
      expected = true;
    };
  };
in {
  nixos = lib.mapAttrs (_: testsForHost) (nativeHosts self.nixosConfigurations);
  darwin = lib.mapAttrs (_: testsForHost) (nativeHosts self.darwinConfigurations);
}
