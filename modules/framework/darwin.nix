{
  config,
  lib,
  inputs,
  evalModulesModule,
  featureIndex,
  ...
}: let
  cfg = config.darwin;
in {
  options.darwin = {
    configurations = lib.mkOption {
      description = "Named nix-darwin systems. Each key selects system and Home Manager features and must be unique across platforms.";
      example = lib.literalExpression "{ studio.module = import ./host.nix; }";
      type = lib.types.lazyAttrsOf (
        lib.types.submodule (
          {name, ...}: {
            imports = [
              evalModulesModule
              {
                fn = inputs.nix-darwin.lib.darwinSystem;
                module = {
                  config,
                  pkgs,
                  ...
                }: {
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
                  imports = (featureIndex name).darwin;
                  home-manager.sharedModules = (featureIndex name).homeManager;
                };
              }
            ];
          }
        )
      );
    };
  };

  config.flake.darwinConfigurations =
    lib.mapAttrs (_: {evaluation, ...}: evaluation) cfg.configurations;
}
