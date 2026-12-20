_: {
  repository.features = [
    {
      homeManager = {
        targets = ["rwslaptop" "studio"];
        module = {pkgs, ...}: {
          home.packages = [pkgs.opentofu];
        };
      };
    }
  ];
}
