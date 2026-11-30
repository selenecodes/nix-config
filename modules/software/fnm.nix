let
  packageModule = {pkgsStable, ...}: {environment.systemPackages = [pkgsStable.fnm];};
in
  _: {
    repository.features = [
      {
        nixos = {
          targets = ["*"];
          module = packageModule;
        };
        darwin = {
          targets = ["*"];
          module = packageModule;
        };
        homeManager = {
          targets = ["*"];
          module = {lib, ...}: {
            programs.zsh.initContent = lib.mkBefore ''
              eval "$(fnm env)"
            '';
          };
        };
      }
    ];
  }
