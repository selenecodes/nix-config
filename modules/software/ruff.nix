_: {
  repository.features = [
    {
      homeManager = {
        targets = ["*"];
        module.programs.ruff.enable = true;
      };
    }
  ];
}
