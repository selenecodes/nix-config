_: {
  repository.features = [
    {
      homeManager = {
        targets = ["*"];
        module.programs.ripgrep.enable = true;
      };
    }
  ];
}
