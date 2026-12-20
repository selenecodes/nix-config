_: {
  repository.features = [
    {
      homeManager = {
        targets = ["*"];
        module = {pkgs, ...}: {
          home.packages = [pkgs.deadnix];
        };
      };
    }
  ];
}
