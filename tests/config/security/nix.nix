{
  lib,
  self,
  nativeHosts,
}: let
  hosts = nativeHosts (self.nixosConfigurations // self.darwinConfigurations);
  settingsFor = names: lib.mapAttrs (_: host: lib.getAttrs names host.config.nix.settings);
in {
  # Lists merge, so this also fails when a module adds "*" or a group.
  # This test tests daemon privileges to ensure only root is trusted to control builds.
  testOnlyRootAndPrimaryUserReachTheDaemon = {
    expr = settingsFor ["allowed-users" "trusted-users"] hosts;
    expected =
      lib.mapAttrs (_: host: {
        allowed-users = ["root" host.config.myConfig.user.name];
        trusted-users = ["root"];
      })
      hosts;
  };
  # This test tests download policy to ensure flake configuration cannot bypass signatures.
  testDownloadsAreCheckedAndFlakesCannotChangeSettings = {
    expr = settingsFor ["accept-flake-config" "require-sigs"] hosts;
    expected =
      lib.mapAttrs (_: _: {
        accept-flake-config = false;
        require-sigs = true;
      })
      hosts;
  };
  # This test tests sandbox fallback to ensure Linux builds fail closed.
  testNixosBuildsAreSandboxed = {
    expr = settingsFor ["sandbox" "sandbox-fallback"] (nativeHosts self.nixosConfigurations);
    expected =
      lib.mapAttrs (_: _: {
        sandbox = true;
        sandbox-fallback = false;
      })
      (nativeHosts self.nixosConfigurations);
  };
}
