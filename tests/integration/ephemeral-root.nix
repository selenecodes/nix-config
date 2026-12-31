{
  lib,
  self,
  nativeHosts,
}: let
  inherit (import ../helpers/nixos-hosts.nix {inherit lib self;}) hosts;
in
  lib.optionalAttrs (nativeHosts self.nixosConfigurations != {}) {
    testEphemeralRootKeepsCompiledProfiles = {
      expr = let
        inherit (hosts.gayming.config) environment security;
        directories = lib.concatMap (storage: map (entry: entry.directory) storage.directories) (lib.attrValues environment.persistence);
      in {
        cache = lib.elem "/var/cache/apparmor-d" directories;
        aliases = security.apparmor-d.persistentStoragePaths == lib.attrNames environment.persistence;
      };
      expected = {
        cache = true;
        aliases = true;
      };
    };
  }
