_: {
  repository.features = [
    {
      homeManager = {
        targets = ["*"];
        # Also provides the ls/ll/la/lt/lla zsh aliases.
        module.programs.eza.enable = true;
      };
    }
  ];
}
