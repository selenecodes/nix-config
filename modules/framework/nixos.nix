{
  config,
  lib,
  inputs,
  evalModulesModule,
  featureIndex,
  ...
}: let
  cfg = config.nixos;
in {
  options.nixos = {
    configurations = lib.mkOption {
      description = "Named NixOS systems. Each key selects system and Home Manager features and must be unique across platforms.";
      example = lib.literalExpression "{ gayming.module = import ./host.nix; }";
      type = lib.types.lazyAttrsOf (
        lib.types.submodule (
          {name, ...}: {
            imports = [
              evalModulesModule
              {
                fn = lib.nixosSystem;
                module = {
                  config,
                  pkgs,
                  ...
                }: {
                  networking.hostName = lib.mkDefault name;
                  _module.args = {
                    pkgsStable = import inputs.nixpkgs-stable {
                      system = pkgs.stdenv.hostPlatform.system;
                      inherit (config.nixpkgs) config overlays;
                    };
                  };
                };
              }
              {
                module = {
                  imports = (featureIndex name).nixos;
                  home-manager.sharedModules = (featureIndex name).homeManager;
                };
              }
            ];
          }
        )
      );
    };
  };

  config.flake.nixosConfigurations =
    lib.mapAttrs (_: {evaluation, ...}: evaluation) cfg.configurations;
}
