{lib, ...}: let
  inventory = builtins.fromJSON (builtins.readFile ../../inventory/hosts.json);
  featureFor = name: host: {
    ${host.platform} = {
      targets = [name];
      module = {
        options.myConfig.security.profile = lib.mkOption {
          type = lib.types.enum ["strict" "desktop" "darwin"];
          readOnly = true;
          default = host.profile;
          description = "Security profile assigned by inventory/hosts.json";
        };
      };
    };
  };
in {
  repository.features = lib.mapAttrsToList featureFor inventory;
}
