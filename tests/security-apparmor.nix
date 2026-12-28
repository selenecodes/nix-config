{
  lib,
  self,
}: let
  hosts = lib.getAttrs ["gayming" "rwslaptop"] self.nixosConfigurations;
  onBoth = f: lib.mapAttrs (_: host: f host.config) hosts;
  both = value: lib.mapAttrs (_: _: value) hosts;
in {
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
  testLoadingProfilesStopsNoPrograms = {
    expr = onBoth (config: config.security.apparmor.killUnconfinedConfinables);
    expected = both false;
  };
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
  # Compiling takes minutes, and apparmor.service runs before the login screen.
  testBootDoesNotWaitForCompiling = {
    expr = onBoth (config: let
      inherit (config.systemd.services) apparmor apparmor-d-compile;
    in {
      atBoot = map (lib.hasSuffix "-apparmor-d-load-cached") apparmor.serviceConfig.ExecStartPost;
      type = apparmor-d-compile.serviceConfig.Type;
      inherit (apparmor-d-compile) before wantedBy;
    });
    expected = both {
      atBoot = [true];
      type = "exec";
      before = [];
      wantedBy = ["multi-user.target"];
    };
  };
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
