{inputs, ...}: {
  repository.features = [
    {
      homeManager = {
        targets = ["*"];
        # `, <command>` runs any nixpkgs program without installing it. The
        # prebuilt database is updated weekly with the flake input.
        module = {
          imports = [inputs.nix-index-database.homeModules.default];
          programs.nix-index-database.comma.enable = true;
        };
      };
    }
  ];
}
