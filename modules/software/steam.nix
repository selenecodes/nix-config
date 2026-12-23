_: {
  repository.features = [
    {
      nixos = {
        targets = ["gayming"];
        module = {pkgs, ...}: {
          programs.steam = {
            enable = true;
            # Remote Play is not used. Hosting a game does not need these ports.
            remotePlay.openFirewall = false;
            dedicatedServer.openFirewall = false;
            gamescopeSession.enable = true;
            extraCompatPackages = [pkgs.proton-ge-bin];
          };
        };
      };
    }
  ];
}
