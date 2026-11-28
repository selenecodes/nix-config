{inputs, ...}: let
  names = ["BIFROST_ADMIN_PASSWORD" "SIGRID_MCP_TOKEN" "GITLAB_PAT"];
  secrets = builtins.listToAttrs (map (name: {
      inherit name;
      value = {
        owner = "selene";
        mode = "0400";
      };
    })
    names);
  common = {config, ...}: {
    sops = {
      defaultSopsFile = ../../secrets/bifrost.json;
      defaultSopsFormat = "json";
      age.keyFile = "${config.users.users.selene.home}/.config/sops/age/keys.txt";
      age.sshKeyPaths = [];
      inherit secrets;
    };
  };
in {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module = {
          imports = [inputs.sops-nix.nixosModules.sops common];
          sops.secrets = builtins.listToAttrs (map (name: {
              inherit name;
              value.restartUnits = ["bifrost-compose.service"];
            })
            names);
        };
      };
      darwin = {
        targets = ["*"];
        module.imports = [inputs.sops-nix.darwinModules.sops common];
      };
    }
  ];
}
