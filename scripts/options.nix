{
  lib,
  pkgs,
  framework,
  hosts,
}: let
  # The evaluator accepts an open argument set and returns opaque platform
  # outputs. Only these adapter fields need heterogeneous attribute types.
  adapterField = loc:
    builtins.length loc
    == 4
    && builtins.elem (builtins.head loc) ["nixos" "darwin"]
    && builtins.elemAt loc 1 == "configurations"
    && builtins.elem (lib.last loc) ["fn" "evaluation" "args"];
  permissive = type:
    builtins.elem type.name ["anything" "raw" "attrs" "unspecified"]
    || lib.any permissive (builtins.attrValues (type.nestedTypes or {}));
  validExample = type: value:
    type.check value && (type.name != "listOf" || lib.all (validExample type.nestedTypes.elemType) value);
  packagePath = package:
    if builtins.isAttrs package
    then package.path or [package.name]
    else lib.toList package;
  validate = tree:
    lib.all (
      opt: let
        name = lib.showOption opt.loc;
        example = opt.example or null;
        literal = builtins.isAttrs example && builtins.elem (example._type or "") ["literalExpression" "literalMD"];
        sub = opt.type.getSubOptions opt.loc;
      in
        assert lib.assertMsg (opt ? description && lib.isString opt.description && lib.trim opt.description != "") "Missing description for ${name}";
        assert lib.assertMsg (opt ? type && (adapterField opt.loc || !(permissive opt.type))) "Missing or loose type for ${name}";
        assert lib.assertMsg (!(opt ? example) || literal || validExample opt.type example) "Invalid example for ${name}";
        assert lib.assertMsg (lib.all (p: lib.hasAttrByPath (packagePath p) pkgs) (opt.relatedPackages or [])) "Unknown related package for ${name}";
          validate (builtins.removeAttrs sub ["_module"])
    ) (lib.collect lib.isOption tree);
  render = options: let
    docs = pkgs.nixosOptionsDoc {
      inherit options;
      transformOptions = opt:
        opt
        // {
          # Bare relative paths are interpreted as Nixpkgs links by the renderer.
          declarations =
            map (file: {
              name = lib.removePrefix "${toString ../.}/" (builtins.head (lib.splitString ", via option " (toString file)));
            })
            opt.declarations;
        };
    };
  in
    assert validate options;
    assert lib.assertMsg (docs.optionsNix != {}) "No visible repository options"; docs;
  perHost = host: let
    inherit (host.options.home-manager) users;
    home = users.type.getSubOptions users.loc;
  in
    render {
      inherit (host.options) myConfig;
      home-manager.users.myConfig = home.myConfig;
    };
in
  {framework = render framework;} // lib.mapAttrs (_: perHost) hosts
