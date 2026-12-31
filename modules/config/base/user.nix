# The primary user and the Home Manager settings every host shares.
# Hosts set `myConfig.user.name` and keep only what differs: groups, keys,
# state versions and per-host files.
{inputs, ...}: let
  userOption = {lib, ...}: {
    options.myConfig.user.name = lib.mkOption {
      type = lib.types.nonEmptyStr;
      example = "alex";
      description = "Required login name of the account managed by Home Manager. It also determines secret ownership and the user running the gateway.";
    };
  };
  homeManager = {pkgsStable, ...}: {
    home-manager = {
      useGlobalPkgs = true;
      useUserPackages = true;
      extraSpecialArgs = {inherit pkgsStable;};
      backupFileExtension = "backup";
      sharedModules = [inputs.catppuccin.homeModules.catppuccin];
    };
  };
in {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module = {
          config,
          pkgs,
          ...
        }: let
          inherit (config.myConfig.user) name;
        in {
          imports = [
            inputs.home-manager.nixosModules.home-manager
            userOption
            homeManager
          ];

          # isNormalUser defaults the home directory to /home/<name>.
          users.users.${name} = {
            isNormalUser = true;
            shell = pkgs.zsh;
          };
        };
      };
      darwin = {
        targets = ["*"];
        module = {
          config,
          lib,
          ...
        }: let
          inherit (config.myConfig.user) name;
        in {
          imports = [
            inputs.home-manager.darwinModules.home-manager
            userOption
            homeManager
          ];

          system.primaryUser = name;
          users.users.${name} = {
            inherit name;
            home = lib.mkDefault "/Users/${name}";
          };
        };
      };
    }
  ];
}
