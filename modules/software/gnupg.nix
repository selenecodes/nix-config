let
  packageModule = {pkgs, ...}: {environment.systemPackages = [pkgs.gnupg];};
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
          module.programs.zsh.initContent = ''
            GPG_TTY=$(tty)
            export GPG_TTY
          '';
        };
      }
    ];
  }
