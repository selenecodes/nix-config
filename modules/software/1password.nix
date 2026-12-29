_: {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module = {config, ...}: {
          programs._1password.enable = true;
          programs._1password-gui = {
            enable = true;
            polkitPolicyOwners = [config.myConfig.user.name];
          };
        };
      };
      darwin = {
        targets = ["*"];
        module = {pkgs, ...}: {
          programs._1password.enable = true;
          environment.systemPackages = with pkgs; [_1password-cli _1password-gui];
        };
      };
      homeManager = {
        targets = ["*"];
        module = {
          lib,
          pkgs,
          ...
        }: {
          myConfig.ssh.identityAgent =
            if pkgs.stdenv.hostPlatform.isDarwin
            then "\"~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock\""
            else "~/.1password/agent.sock";

          systemd.user.services = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
            _1password = {
              Unit = {
                Description = "Start 1Password in the desktop session";
                PartOf = ["graphical-session.target"];
                After = ["graphical-session.target"];
              };
              Service = {
                ExecStart = "${pkgs._1password-gui}/bin/1password --silent";
                Restart = "on-failure";
              };
              Install.WantedBy = ["graphical-session.target"];
            };
          };
        };
      };
    }
  ];
}
