{
  lib,
  hosts,
  nixosHosts,
}: let
  settingsFor = names: lib.mapAttrs (_: host: lib.getAttrs names host.config.nix.settings);
in {
  # Lists merge, so this also fails when a module adds "*" or a group.
  testOnlyRootAndPrimaryUserReachTheDaemon = {
    expr = settingsFor ["allowed-users" "trusted-users"] hosts;
    expected =
      lib.mapAttrs (_: host: {
        allowed-users = ["root" host.config.myConfig.user.name];
        trusted-users = ["root"];
      })
      hosts;
  };
  testDownloadsAreCheckedAndFlakesCannotChangeSettings = {
    expr = settingsFor ["accept-flake-config" "require-sigs"] hosts;
    expected =
      lib.mapAttrs (_: _: {
        accept-flake-config = false;
        require-sigs = true;
      })
      hosts;
  };
  testNixosBuildsAreSandboxed = {
    expr = settingsFor ["sandbox" "sandbox-fallback"] nixosHosts;
    expected =
      lib.mapAttrs (_: _: {
        sandbox = true;
        sandbox-fallback = false;
      })
      nixosHosts;
  };
  # Any module, including one from a flake input, can add a cache. Fail when one does.
  testNixosUsesOnlyKnownCaches = {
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
      nixosHosts;
    expected =
      lib.mapAttrs (_: _: {
        substituters = ["https://cache.nixos-cuda.org" "https://cache.nixos.org" "https://nix-community.cachix.org"];
        keys = [
          "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M="
          "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
          "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
        ];
        users = ["root"];
        optional = [];
        signatures = true;
      })
      nixosHosts;
  };
}
