{inputs, ...}: let
  username = "selene";
in {
  darwin.configurations.studio.module = {
    imports = [
      inputs.nix-homebrew.darwinModules.nix-homebrew
    ];

    myConfig.user.name = username;

    nix-homebrew = {
      enable = true;
      user = username;
      enableRosetta = true;
    };

    home-manager = {
      overwriteBackup = true;
      users.${username} = {
        home.stateVersion = "26.05";
      };
    };

    nixpkgs.hostPlatform = "aarch64-darwin";
    networking.knownNetworkServices = [
      "Ethernet"
      "Thunderbolt Bridge"
      "Wi-Fi"
    ];
  };
}
