{
  config,
  lib,
  ...
}: let
  facet = lib.types.submodule {
    options = {
      targets = lib.mkOption {
        type = lib.types.listOf lib.types.nonEmptyStr;
        example = ["gayming" "rwslaptop"];
        description = "Distinct output names on this platform. Use the singleton list [ \"*\" ] for all outputs. Empty lists and mixed wildcards are rejected.";
      };
      module = lib.mkOption {
        type = lib.types.deferredModule;
        description = "Module to merge into each selected system or Home Manager configuration.";
        example = lib.literalExpression "import ./feature.nix";
      };
    };
  };
  feature = lib.types.submodule {
    options = {
      nixos = lib.mkOption {
        description = "Feature definitions for NixOS systems. Null skips this layer.";
        type = lib.types.nullOr facet;
        default = null;
      };
      darwin = lib.mkOption {
        description = "Feature definitions for nix-darwin systems. Null skips this layer.";
        type = lib.types.nullOr facet;
        default = null;
      };
      homeManager = lib.mkOption {
        description = "Feature definitions for Home Manager profiles on either platform. Null skips this layer.";
        type = lib.types.nullOr facet;
        default = null;
      };
    };
  };
  targetsByFacet = {
    nixos = builtins.attrNames config.nixos.configurations;
    darwin = builtins.attrNames config.darwin.configurations;
    homeManager = lib.unique (targetsByFacet.nixos ++ targetsByFacet.darwin);
  };
  validateTargets = facetName: targets: let
    explicitTargets = lib.remove "*" targets;
    unknownTargets = lib.subtractLists targetsByFacet.${facetName} explicitTargets;
  in
    assert lib.assertMsg (targets != []) "repository feature ${facetName} targets must not be empty";
    assert lib.assertMsg (lib.length targets == lib.length (lib.unique targets)) "repository feature ${facetName} targets must not contain duplicates";
    assert lib.assertMsg (!(lib.elem "*" targets && explicitTargets != [])) "repository feature ${facetName} targets must not combine * with explicit targets";
    assert lib.assertMsg (unknownTargets == []) "repository feature ${facetName} has unknown targets: ${lib.concatStringsSep ", " unknownTargets}"; targets;
  modulesFor = facetName: target:
    lib.concatMap (
      record: let
        facetRecord = record.${facetName};
        targets =
          if facetRecord == null
          then []
          else validateTargets facetName facetRecord.targets;
      in
        lib.optional (
          facetRecord
          != null
          && (lib.elem "*" targets || lib.elem target targets)
        )
        facetRecord.module
    )
    config.repository.features;
in {
  options.repository.features = lib.mkOption {
    description = "Feature records contributed by repository modules. Each optional facet selects the outputs that receive its module.";
    type = lib.types.listOf feature;
    default = [];
    internal = true;
    visible = false;
  };

  config._module.args.featureIndex = target: {
    nixos = modulesFor "nixos" target;
    darwin = modulesFor "darwin" target;
    homeManager = modulesFor "homeManager" target;
  };
}
