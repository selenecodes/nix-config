_: {
  repository.features = [
    {
      homeManager = {
        targets = ["*"];
        module = {pkgsStable, ...}: {
          home.packages = [pkgsStable.azure-cli];
        };
      };
    }
  ];
}
