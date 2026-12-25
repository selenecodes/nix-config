{
  lib,
  self,
}: let
  host = self.nixosConfigurations.rwslaptop;
  withSandbox = settings: host.extendModules {modules = [{myConfig.security.appSandbox = settings;}];};
  enabled = withSandbox {
    signal.enable = true;
    slack.enable = true;
    obsidian = {
      enable = true;
      vaults = ["/home/selene/Test vault"];
    };
  };
  apps = lib.getAttrs ["obsidian" "signal-desktop" "slack"] enabled.pkgs;
  # The installed copies of these apps, from the system and from Home Manager.
  installed = {config, ...}:
    builtins.filter (name: builtins.match "(nixpak-)?(obsidian|signal-desktop|slack)-[0-9].*" name != null) (
      map (package: package.name or "") (config.environment.systemPackages ++ config.home-manager.users.selene.home.packages)
    );
  sandboxed = lib.hasPrefix "nixpak-";
  failedAssertions = settings:
    lib.length (builtins.filter ({
      assertion,
      message,
    }:
      !assertion && lib.hasInfix "appSandbox" message)
    (withSandbox settings).config.assertions);
  # Every path an app gets, as text. Paths below the home folder are stored without it.
  paths = app: builtins.toJSON app.passthru.config.bubblewrap.bind;
  appsWith = path: builtins.attrNames (lib.filterAttrs (_: app: lib.hasInfix path (paths app)) apps);
in {
  testSandboxIsOffByDefault = {
    expr = map (name: lib.any sandboxed (installed self.nixosConfigurations.${name})) ["gayming" "rwslaptop"];
    expected = [false false];
  };
  testEveryInstalledCopyIsSandboxed = {
    expr = {
      count = lib.length (installed enabled);
      all = lib.all sandboxed (installed enabled);
    };
    expected = {
      count = 3;
      all = true;
    };
  };
  testAppsOnlyGetTheirOwnData = {
    expr = lib.genAttrs ["/.config/Signal" "/.config/Slack" "/.config/obsidian" "/Test vault"] appsWith;
    expected = {
      "/.config/Signal" = ["signal-desktop"];
      "/.config/Slack" = ["slack"];
      "/.config/obsidian" = ["obsidian"];
      "/Test vault" = ["obsidian"];
    };
  };
  testCredentialsAreNotShared = {
    expr = lib.concatMap appsWith [".ssh" ".gnupg" "sops" "keyrings" "/run/secrets" "docker.sock" "dbus" ".X11-unix"];
    expected = [];
  };
  testRunningAppIsFoundAgain = {
    # Without a shared /tmp, opening a link would start a second copy on the same database.
    expr = appsWith ''"/tmp"'';
    expected = builtins.attrNames apps;
  };
  testOnlyChatAppsGetSoundAndWebcam = {
    expr = {
      sound = builtins.attrNames (lib.filterAttrs (_: app: app.passthru.config.bubblewrap.sockets.pulse) apps);
      webcam = appsWith "/dev/video0";
    };
    expected = {
      sound = ["signal-desktop" "slack"];
      webcam = ["signal-desktop" "slack"];
    };
  };
  testPortalFilesAreReadyAtLogin = {
    expr = {
      started = lib.elem "xdg-document-portal.service" enabled.config.systemd.user.targets.graphical-session.wants;
      # A service set here would lose the PATH it needs to share files.
      unchanged = !(enabled.config.systemd.user.services ? xdg-document-portal);
    };
    expected = {
      started = true;
      unchanged = true;
    };
  };
  testObsidianNeedsSafeVaults = {
    expr = map (vaults:
      failedAssertions {
        obsidian = {
          enable = true;
          inherit vaults;
        };
      }) [[] ["/home/selene"] ["/home"] ["/home/selene/Notes"]];
    expected = [1 1 1 0];
  };
}
