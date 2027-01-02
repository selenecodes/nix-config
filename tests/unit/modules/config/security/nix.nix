{
  lib,
  self,
  nativeHosts,
}: let
  hosts = self.nixosConfigurations // self.darwinConfigurations;
  settingsFor = names: lib.mapAttrs (_: host: lib.getAttrs names host.config.nix.settings);
in
  lib.optionalAttrs (nativeHosts self.nixosConfigurations != {}) {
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
      expr = settingsFor ["sandbox" "sandbox-fallback"] self.nixosConfigurations;
      expected =
        lib.mapAttrs (_: _: {
          sandbox = true;
          sandbox-fallback = false;
        })
        self.nixosConfigurations;
    };
  }
