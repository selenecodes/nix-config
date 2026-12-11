_: let
  topology = import ../../../lib/ai/topology.nix;
  shared = {
    nix.settings = {
      experimental-features = ["nix-command" "flakes"];
      # 256 MiB; the 1 MiB default stalls large downloads ("download buffer is full").
      download-buffer-size = 268435456;
      substituters = [
        "https://cache.nixos.org"
        "https://nix-community.cachix.org"
      ];
      trusted-public-keys = [
        "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
        "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      ];
    };
    # Weekly; keeps the last 5 generations regardless of age, plus anything from the last 7 days.
    programs.nh = {
      enable = true;
      clean = {
        enable = true;
        extraArgs = "--keep 5 --keep-since 7d";
      };
    };
    nixpkgs.config.allowUnfree = true;
  };
in {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module = {
          imports = [shared];
          nix.settings.auto-optimise-store = true;
        };
      };
      darwin = {
        targets = ["*"];
        module = {
          imports = [shared];
          # auto-optimise-store can corrupt the store on darwin; use the scheduled job.
          nix.optimise.automatic = true;
        };
      };
      homeManager = {
        targets = ["*"];
        module = {
          programs.mcp = {
            enable = true;
            servers.bifrost.url = topology.bifrost.mcpUrl;
          };
        };
      };
    }
  ];
}
