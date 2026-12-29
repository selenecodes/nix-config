_: {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module = {pkgs, ...}: {
          services = {
            pcscd.enable = true;
            udev.packages = [pkgs.yubikey-personalization];
          };

          environment.systemPackages = with pkgs; [
            yubikey-manager
            yubioath-flutter
            yubikey-touch-detector
          ];
        };
      };
      homeManager = {
        targets = ["*"];
        module = {
          myConfig.git.signing.key = "~/.ssh/id_git_signing.pub";
        };
      };
    }
  ];
}
