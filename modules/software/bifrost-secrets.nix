{inputs, ...}: let
  names = ["BIFROST_ADMIN_PASSWORD" "SIGRID_MCP_TOKEN" "GITLAB_PAT"];
  commonFor = platform: {config, ...}: let
    username =
      if platform == "darwin"
      then config.system.primaryUser
      else config.myConfig.user.name;
    user = config.users.users.${username};
  in {
    sops = {
      defaultSopsFile = ../../secrets/bifrost.json;
      defaultSopsFormat = "json";
      age.keyFile = "${user.home}/.config/sops/age/keys.txt";
      age.sshKeyPaths = [];
      secrets = builtins.listToAttrs (map (name: {
          inherit name;
          value = {
            owner = user.name;
            mode = "0400";
          };
        })
        names);
    };
  };
in {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module = {
          imports = [inputs.sops-nix.nixosModules.sops (commonFor "linux")];
          sops.secrets = builtins.listToAttrs (map (name: {
              inherit name;
              value.restartUnits = ["bifrost-compose.service"];
            })
            names);
        };
      };
      darwin = {
        targets = ["*"];
        module.imports = [inputs.sops-nix.darwinModules.sops (commonFor "darwin")];
      };
    }
  ];
}
