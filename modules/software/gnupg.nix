_: {
  repository.features = [
    {
      homeManager = {
        targets = ["*"];
        module = {pkgs, ...}: {
          home.packages = [pkgs.gnupg];
          programs.zsh.initContent = ''
            GPG_TTY=$(tty)
            export GPG_TTY
          '';
        };
      };
    }
  ];
}
