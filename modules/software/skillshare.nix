{inputs, ...}: {
  repository.features = [
    {
      homeManager = {
        targets = ["*"];
        module = {pkgs, ...}: {
          home.packages = [inputs.skillshare.packages.${pkgs.stdenv.hostPlatform.system}.default];
        };
      };
    }
  ];
}
