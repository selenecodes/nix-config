{
  lib,
  linuxHosts,
}: let
  hosts = lib.getAttrs ["gayming" "rwslaptop"] linuxHosts;
  onBoth = f: lib.mapAttrs (_: host: f host.config) hosts;
  both = value: lib.mapAttrs (_: _: value) hosts;
in {
  # This test tests Docker service paths to ensure the daemon can load confinement profiles.
  testDockerCanFindAppArmorParser = {
    expr =
      lib.mapAttrs (_: host:
        lib.elem host.pkgs.apparmor-parser host.config.systemd.services.docker.path)
      hosts;
    expected = both true;
  };
  # This test tests initial profile mode to ensure rollout reports violations before enforcement.
  testCollectionStartsInComplainMode = {
    expr = onBoth (config: {
      inherit (config.security.apparmor-d) enable mode profiles;
      apparmor = config.security.apparmor.enable;
    });
    expected = both {
      enable = true;
      mode = "complain";
      profiles = {};
      apparmor = true;
    };
  };
  # The CIS preset turns this on. It would stop the desktop when profiles load.
  # This test tests profile loading to ensure activation preserves running applications.
  testLoadingProfilesStopsNoPrograms = {
    expr = onBoth (config: config.security.apparmor.killUnconfinedConfinables);
    expected = both false;
  };
  # This test tests compiled policy storage to ensure reboots retain the cache.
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
  # This test tests security module ordering to ensure AppArmor coexists with other protections.
  testOtherSecurityModulesStayActive = {
    # BPF has to be last. See nixos/modules/security/default.nix in nixpkgs.
    expr = onBoth (config: {
      others = lib.subtractLists config.security.lsm ["landlock" "yama" "apparmor" "bpf"];
      last = lib.last config.security.lsm;
    });
    expected = both {
      others = [];
      last = "bpf";
    };
  };
}
