{
  description = "Zenful system flake";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    nixpkgs-stable.url = "github:nixos/nixpkgs/nixos-26.05";
    nix-mineral = {
      url = "github:nix-community/nix-mineral";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
    };
    # Only its AppArmor module and package are used.
    security-nix = {
      url = "github:Yunor743/security.nix";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
    nix-unit = {
      url = "github:nix-community/nix-unit";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    skillshare = {
      url = "github:runkids/skillshare/v0.30.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-homebrew.url = "github:zhaofengli/nix-homebrew";
    home-manager = {
      url = "github:nix-community/home-manager/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    opencode = {
      url = "github:anomalyco/opencode/v2.4.1";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    import-tree = {
      url = "github:vic/import-tree";
      flake = false;
    };
    caelestia-shell = {
      url = "github:caelestia-dots/shell/v2.5.0";
      # Quickshell's Hyprland IPC types are incompatible with Qt 6.12.
      inputs.nixpkgs.follows = "nixpkgs-stable";
      # Quickshell's official GitHub mirror. Its own server, git.outfoxxed.me, started asking for a login.
      # See: https://github.com/quickshell-mirror/quickshell#readme
      inputs.quickshell = {
        url = "github:quickshell-mirror/quickshell";
        # Caelestia sets this too, but Nix ignores that when the URL is replaced here.
        inputs.nixpkgs.follows = "nixpkgs-stable";
      };
    };
    caelestia-dots.url = "github:caelestia-dots/caelestia";
    caelestia-dots.flake = false;
    sweet-theme.url = "github:EliverLara/Sweet/nova";
    sweet-theme.flake = false;
    catppuccin.url = "github:catppuccin/nix/d2b653be78294630715f2a638485fceb24e392a6";
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Signs the boot files for Secure Boot. Only used when myConfig.security.secureBoot is on.
    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.2.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Only its NixOS module is used, so its own test inputs follow ours.
    impermanence = {
      url = "github:nix-community/impermanence";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs:
    inputs.flake-parts.lib.mkFlake {inherit inputs;} {
      imports = [(import inputs.import-tree ./modules)];
      _module.args.lib = inputs.nixpkgs.lib;
    };
}
