{lib}: let
  input = {
    outPath = "/parent";
    inputs.child.outPath = "/nested";
  };
  framework = import ../../modules/framework/testing.nix {
    inherit lib;
    options = {};
    inputs = {
      self = {};
      inherit input;
    };
  };
in {
  # This test tests sandbox inputs to ensure transitive dependencies resolve offline.
  testSandboxIncludesNestedInputsAndExcludesSelf = {
    expr =
      (framework.perSystem {
        pkgs = {};
        system = "x86_64-linux";
      }).nix-unit.inputs;
    expected = {
      input = "/parent";
      "input/child" = "/nested";
    };
  };
}
