{lib}: let
  # Only force validation. The native flake checks run the actual renderer.
  inspect = declaration: let
    evaluation = lib.evalModules {modules = [{options.sample = lib.mkOption declaration;}];};
    docs = import ../../scripts/options.nix {
      inherit lib;
      pkgs.nixosOptionsDoc = _: {optionsNix.sample = {};};
      hosts = {};
      framework = {inherit (evaluation.options) sample;};
    };
  in
    builtins.attrNames docs.framework.optionsNix;
in {
  # This test tests missing descriptions to ensure readers can understand public settings.
  testOptionReferenceRejectsUndocumentedSettings = {
    expr = inspect {type = lib.types.bool;};
    expectedError.msg = "Missing description for sample";
  };
  # This test tests implicit types to ensure a missing type cannot silently permit arbitrary values.
  testOptionReferenceRejectsUntypedSettings = {
    expr = inspect {description = "Example toggle.";};
    expectedError.msg = "Missing or loose type for sample";
  };
  # This test tests nested types to ensure a list cannot hide an unrestricted element type.
  testOptionReferenceRejectsListsOfAnything = {
    expr = inspect {
      type = lib.types.listOf lib.types.anything;
      description = "Example list.";
    };
    expectedError.msg = "Missing or loose type for sample";
  };
  # This test tests a malformed example to ensure readers can copy typed lists safely.
  testOptionReferenceChecksEachExamplePort = {
    expr = inspect {
      type = lib.types.listOf lib.types.port;
      description = "Listener ports.";
      example = [443 65536];
    };
    expectedError.msg = "Invalid example for sample";
  };
}
