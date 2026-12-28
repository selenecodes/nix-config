{
  lib,
  self,
  includeSystemEvaluation ? true,
  evaluationSystem ? null,
}: let
  nixosNames = builtins.attrNames self.nixosConfigurations;
  darwinNames = builtins.attrNames self.darwinConfigurations;
  nativeHosts =
    lib.filterAttrs (_: host:
      evaluationSystem == null || host.pkgs.stdenv.hostPlatform.system == evaluationSystem);
  editorTestsForHost = host: let
    inherit (host.config.home-manager.users.selene) programs;
  in {
    testZedReplacesVscode = {
      expr = programs.zed-editor.enable && !programs.vscode.enable;
      expected = true;
    };
    testNeovimRemainsDefaultEditor = {
      expr = programs.neovim.defaultEditor && !programs.zed-editor.defaultEditor;
      expected = true;
    };
  };
  shellTestsForHost = host: {
    testZshLoadsPackagedCompletionsInOrder = {
      expr = let
        inherit (host.config.home-manager.users.selene.programs.zsh) defaultKeymap initContent;
        parts = lib.splitString "source $ZSH/oh-my-zsh.sh" initContent;
        beforeCompinit = builtins.head parts;
        afterCompinit = lib.last parts;
        beforeFzfTab = builtins.head (lib.splitString "/share/fzf-tab/fzf-tab.plugin.zsh" afterCompinit);
        completionsPath = builtins.unsafeDiscardStringContext "${host.pkgs.zsh-completions}/share/zsh/site-functions";
      in
        defaultKeymap
        == "emacs"
        && lib.length parts == 2
        && lib.hasInfix completionsPath beforeCompinit
        && lib.hasInfix "/share/fzf/completion.zsh" beforeFzfTab
        && lib.hasInfix "/share/fzf-tab/fzf-tab.plugin.zsh" afterCompinit;
      expected = true;
    };
  };
  bifrostUserTestsForHost = platform: host: let
    username = "bifrost-test";
    home =
      if platform == "darwin"
      then "/Users/${username}"
      else "/srv/${username}";
    renamedHost = host.extendModules {
      modules = [
        ({lib, ...}: {
          myConfig.user.name = lib.mkForce username;
          users.users.${username}.home = home;
        })
      ];
    };
  in {
    testBifrostUsesConfiguredUser = {
      expr = let
        inherit (renamedHost) config;
      in {
        keyFile = config.sops.age.keyFile;
        owners = lib.unique (map (secret: secret.owner) (builtins.attrValues config.sops.secrets));
        runtime =
          if platform == "darwin"
          then config.launchd.user.agents.bifrost-compose.serviceConfig.StandardOutPath
          else config.systemd.services.bifrost-compose.serviceConfig.User;
      };
      expected = {
        keyFile = "${home}/.config/sops/age/keys.txt";
        owners = [username];
        runtime =
          if platform == "darwin"
          then "${home}/Library/Logs/bifrost-compose.out.log"
          else username;
      };
    };
  };
in {
  sharedNixSettings = let
    expectedSubstituters = [
      "https://cache.nixos.org"
      "https://nix-community.cachix.org"
    ];
    expectedKeys = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
    ];
    testsForHost = host: {
      testExperimentalFeatures = {
        expr = let
          features = host.config.nix.settings.experimental-features;
        in
          if builtins.isString features
          then features == "nix-command flakes"
          else lib.all (feature: lib.elem feature features) ["nix-command" "flakes"];
        expected = true;
      };
      testCommonSubstituters = {
        expr = lib.all (substituter: lib.elem substituter host.config.nix.settings.substituters) expectedSubstituters;
        expected = true;
      };
      testCommonKeys = {
        expr = lib.all (key: lib.elem key host.config.nix.settings.trusted-public-keys) expectedKeys;
        expected = true;
      };
      testAllowUnfree = {
        expr = host.config.nixpkgs.config.allowUnfree;
        expected = true;
      };
    };
  in {
    nixos = lib.mapAttrs (_: testsForHost) (nativeHosts self.nixosConfigurations);
    darwin = lib.mapAttrs (_: testsForHost) (nativeHosts self.darwinConfigurations);
    # Any module, including one from a flake input, can add a cache. Fail when one does.
    testNixosUsesOnlyKnownCaches = {
      expr =
        lib.mapAttrs (_: host: let
          inherit (host.config.nix) settings;
          sorted = values: lib.naturalSort (lib.unique values);
        in {
          # NixOS adds cache.nixos.org a second time, with a trailing slash.
          substituters = sorted (map (lib.removeSuffix "/") (settings.substituters ++ settings.extra-substituters or []));
          keys = sorted (settings.trusted-public-keys ++ settings.extra-trusted-public-keys or []);
          users = sorted (settings.trusted-users ++ settings.extra-trusted-users or []);
          optional = settings.trusted-substituters or [] ++ settings.extra-trusted-substituters or [];
          signatures = settings.require-sigs;
        })
        (nativeHosts self.nixosConfigurations);
      expected = lib.mapAttrs (_: _: {
        substituters = ["https://cache.nixos-cuda.org" "https://cache.nixos.org" "https://nix-community.cachix.org"];
        keys = [
          "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M="
          "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
          "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
        ];
        users = ["root"];
        optional = [];
        signatures = true;
      }) (nativeHosts self.nixosConfigurations);
    };
    testGaymingKeepsExtraSettings = {
      expr = let
        settings = self.nixosConfigurations.gayming.config.nix.settings;
      in
        settings.auto-optimise-store
        && lib.elem "https://cache.nixos-cuda.org" settings.substituters
        && lib.elem "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M=" settings.trusted-public-keys;
      expected = true;
    };
  };
  testHasNixosOutputs = {
    expr = nixosNames != [];
    expected = true;
  };
  testHasDarwinOutputs = {
    expr = darwinNames != [];
    expected = true;
  };
  testOutputNamesAreGloballyUnique = {
    expr = lib.intersectLists nixosNames darwinNames;
    expected = [];
  };
  nixos = lib.mapAttrs (name: host:
    {
      testDockerEnabled = {
        expr = host.config.virtualisation.docker.enable;
        expected = true;
      };
      testBifrostService = {
        expr = {
          user = host.config.systemd.services.bifrost-compose.serviceConfig.User;
          docker = host.config.systemd.services.bifrost-compose.requires;
          secrets = builtins.attrNames host.config.sops.secrets;
        };
        expected = {
          user = "selene";
          docker = ["docker.service"];
          secrets = ["BIFROST_ADMIN_PASSWORD" "GITLAB_PAT" "SIGRID_MCP_TOKEN"];
        };
      };
      testBifrostRetriesOnFailure = {
        expr = let
          service = host.config.systemd.services.bifrost-compose;
        in {
          restart = service.serviceConfig.Restart;
          delay = service.serviceConfig.RestartSec;
          limit = service.startLimitIntervalSec;
          remainActive = service.serviceConfig.RemainAfterExit;
        };
        expected = {
          restart = "on-failure";
          delay = "30s";
          limit = 0;
          remainActive = true;
        };
      };
      testZedUsesNixPackage = {
        expr = host.config.home-manager.users.selene.programs.zed-editor.package != null;
        expected = true;
      };
      testCaelestiaUsesZedEditor = {
        expr = let
          home = host.config.home-manager.users.selene;
        in {
          launcher = lib.hasInfix ''editor = "zeditor"'' home.xdg.configFile."caelestia/hypr-vars.lua".text;
          zedThemeDisabled = !home.programs.caelestia.cli.settings.theme.enableZed;
          noVscodeActivation = !(home.home.activation ? installCaelestiaVscodeExtension);
        };
        expected = {
          launcher = true;
          zedThemeDisabled = true;
          noVscodeActivation = true;
        };
      };
      testVicinaeReplacesCaelestiaLauncher = {
        expr = let
          home = host.config.home-manager.users.selene;
          vars = home.xdg.configFile."caelestia/hypr-vars.lua".text;
          binds = home.xdg.configFile."caelestia/hypr-user.lua".text;
        in {
          service = home.systemd.user.services ? vicinae;
          caelestiaKeysCleared = lib.all (key: lib.hasInfix ''${key} = ""'' vars) ["kbLauncher" "kbClipboard" "kbEmoji"];
          launcherBound = lib.hasInfix ''hl.bind("SUPER + SUPER_L", toggle_vicinae'' binds;
          canPaste = host.config.hardware.uinput.enable && lib.elem "uinput" host.config.users.users.selene.extraGroups;
        };
        expected = {
          service = true;
          caelestiaKeysCleared = true;
          launcherBound = true;
          canPaste = true;
        };
      };
    }
    // lib.optionalAttrs (name == "gayming") {
      testDesktopDoesNotWaitForNetwork = let
        inherit (host.config.systemd) services;
      in {
        expr = {
          dockerBlocksBoot = builtins.elem "multi-user.target" services.docker.wantedBy;
          tailscaleWaits = lib.intersectLists services.tailscaled.after ["NetworkManager-wait-online.service" "network-online.target"];
          backgroundWaits = lib.all (service:
            builtins.elem "network-online.target" service.after
            && builtins.elem "docker.service" service.requires
            && service.unitConfig.DefaultDependencies == false)
          [services.bifrost-compose services.basalt-prepare];
        };
        expected = {
          dockerBlocksBoot = false;
          tailscaleWaits = [];
          backgroundWaits = true;
        };
      };
    }
    // bifrostUserTestsForHost "linux" host
    // editorTestsForHost host
    // shellTestsForHost host
    // lib.optionalAttrs includeSystemEvaluation {
      testSystemEvaluates = {
        expr = builtins.isString host.config.system.build.toplevel.drvPath;
        expected = true;
      };
    })
  (nativeHosts self.nixosConfigurations);
  darwin = lib.mapAttrs (_: host:
    {
      testZshEnabled = {
        expr = host.config.programs.zsh.enable;
        expected = true;
      };
      testBifrostAgent = {
        expr = {
          runAtLoad = host.config.launchd.user.agents.bifrost-compose.serviceConfig.RunAtLoad;
          retryOnFailure = !host.config.launchd.user.agents.bifrost-compose.serviceConfig.KeepAlive.SuccessfulExit;
          secrets = builtins.attrNames host.config.sops.secrets;
        };
        expected = {
          runAtLoad = true;
          retryOnFailure = true;
          secrets = ["BIFROST_ADMIN_PASSWORD" "GITLAB_PAT" "SIGRID_MCP_TOKEN"];
        };
      };
      testStudioInstallsZedCask = {
        expr = {
          cask = lib.any (cask: cask.name == "zed") host.config.homebrew.casks;
          noNixPackage = host.config.home-manager.users.selene.programs.zed-editor.package == null;
        };
        expected = {
          cask = true;
          noNixPackage = true;
        };
      };
      testVicinaeReplacesRaycast = {
        expr = let
          home = host.config.home-manager.users.selene;
          hasCask = name: lib.any (cask: cask.name == name) host.config.homebrew.casks;
        in {
          vicinae = hasCask "vicinae";
          raycast = hasCask "raycast";
          settings = home.xdg.configFile ? "vicinae/settings.json";
          cleanshot = home.xdg.dataFile ? "vicinae/scripts/cleanshot-capture-area";
        };
        expected = {
          vicinae = true;
          raycast = false;
          settings = true;
          cleanshot = true;
        };
      };
    }
    // bifrostUserTestsForHost "darwin" host
    // editorTestsForHost host
    // shellTestsForHost host
    // lib.optionalAttrs includeSystemEvaluation {
      testSystemEvaluates = {
        expr = builtins.isString host.system.drvPath;
        expected = true;
      };
    })
  (nativeHosts self.darwinConfigurations);
}
