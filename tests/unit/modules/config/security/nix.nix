{
  lib,
  self,
  nativeHosts,
}: let
  hosts = self.nixosConfigurations // self.darwinConfigurations;
  settingsFor = names: lib.mapAttrs (_: host: lib.getAttrs names host.config.nix.settings);
in
  lib.optionalAttrs (nativeHosts self.nixosConfigurations != {}) {
    # This test tests the allowed and trusted users of every host to ensure the merged lists contain
    # no other user, group or wildcard, because the daemon runs as root.
    testOnlyRootAndPrimaryUserCanUseNixDaemon = {
      expr = settingsFor ["allowed-users" "trusted-users"] hosts;
      expected =
        lib.mapAttrs (_: host: {
          allowed-users = ["root" host.config.myConfig.user.name];
          trusted-users = ["root"];
        })
        hosts;
    };
    # This test tests the signature and flake settings of every host to ensure unsigned packages are
    # refused and a flake cannot silently add a cache.
    testHostsRequireSignaturesAndIgnoreFlakeSettings = {
      expr = settingsFor ["accept-flake-config" "require-sigs"] hosts;
      expected =
        lib.mapAttrs (_: _: {
          accept-flake-config = false;
          require-sigs = true;
        })
        hosts;
    };
    # This test tests the sandbox settings of the NixOS hosts to ensure a build cannot see the network
    # or undeclared files and stops when the sandbox does not work.
    testNixosBuildsAlwaysUseTheSandbox = {
      expr = settingsFor ["sandbox" "sandbox-fallback"] self.nixosConfigurations;
      expected =
        lib.mapAttrs (_: _: {
          sandbox = true;
          sandbox-fallback = false;
        })
        self.nixosConfigurations;
    };
  }
