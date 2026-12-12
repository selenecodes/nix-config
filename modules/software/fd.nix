_: {
  repository.features = [
    {
      homeManager = {
        targets = ["*"];
        module.programs.fd.enable = true;
      };
    }
  ];
}
