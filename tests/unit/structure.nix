{lib}: let
  root = ../../.;
  stack = root + "/modules/software/hyprland-caelestia";
  nixFiles = path: builtins.filter (file: lib.hasSuffix ".nix" (toString file)) (lib.filesystem.listFilesRecursive path);
  relative = path: lib.removePrefix "${toString root}/" (toString path);
  usesSharedTargeting = file:
    lib.any (
      line: builtins.match "(^|.*[^[:alnum:]_])hyprlandCaelestia([^[:alnum:]_].*|$)" line != null
    ) (lib.splitString "\n" (builtins.readFile file));
  legacySelectors = lib.concatMap (
    platform:
      map (profile: "config.${platform}.${profile}") [
        "base"
        "audio"
        "bluetooth"
        "networking"
        "nvidia"
        "gaming"
        "personal"
        "work"
      ]
  ) ["nixos" "darwin" "homeManager"];
in {
  testNoLegacyProfileSelectors = {
    expr = map relative (builtins.filter (
      file: lib.any (selector: lib.hasInfix selector (builtins.readFile file)) legacySelectors
    ) (nixFiles (root + "/modules")));
    expected = [];
  };
  testCoupledFeatureFilesExist = {
    expr = builtins.filter (name: !(builtins.pathExists (stack + "/${name}"))) [
      ".interconnected"
      "README.md"
      "default.nix"
    ];
    expected = [];
  };
  testCaelestiaModulesUseSharedTargeting = {
    expr = map relative (builtins.filter (
      file: file != stack + "/default.nix" && !(usesSharedTargeting file)
    ) (nixFiles stack));
    expected = [];
  };
  # A suite has the same path as the file that it tests, or is in a folder named after that file.
  # This catches a module that is moved or removed without its tests.
  testSuitesMirrorTheirSource = {
    expr = let
      unit = root + "/tests/unit";
      hasSource = suite: let
        path = lib.removePrefix "${toString unit}/" (toString suite);
      in
        builtins.pathExists (root + "/${path}") || builtins.pathExists (root + "/${dirOf path}.nix");
    in
      map relative (builtins.filter (suite: !(hasSource suite)) (nixFiles (unit + "/lib") ++ nixFiles (unit + "/modules")));
    expected = [];
  };
  # Only unit/ is loaded, so a suite directly in tests/ would never run. The names of virtual
  # machine tests end in -vm.nix.
  testNoSuiteIsLeftOutsideUnit = {
    expr = builtins.filter (name: lib.hasSuffix ".nix" name && !(lib.hasSuffix "-vm.nix" name)) (builtins.attrNames (builtins.readDir (root + "/tests")));
    expected = ["default.nix"];
  };
}
