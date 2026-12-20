_: {
  repository.features = [
    {
      homeManager = {
        targets = ["*"];
        module = {
          lib,
          pkgsStable,
          ...
        }: {
          home.packages = [pkgsStable.fnm];
          programs.zsh.initContent = lib.mkBefore ''
            eval "$(fnm env)"
          '';
        };
      };
    }
  ];
}
