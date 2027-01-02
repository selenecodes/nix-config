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
  # This test tests the text of every module to ensure modules select hosts through feature targets
  # and not through the old profiles.
  testModulesDoNotUseLegacyProfileSelectors = {
    expr = map relative (builtins.filter (
      file: lib.any (selector: lib.hasInfix selector (builtins.readFile file)) legacySelectors
    ) (nixFiles (root + "/modules")));
    expected = [];
  };
  # This test tests the files that hold the Caelestia modules together to ensure the marker, the
  # explanation and the shared entry point are not removed by accident.
  testCaelestiaDirectoryHasItsRequiredFiles = {
    expr = builtins.filter (name: !(builtins.pathExists (stack + "/${name}"))) [
      ".interconnected"
      "README.md"
      "default.nix"
    ];
    expected = [];
  };
  # This test tests whether each Caelestia module names hyprlandCaelestia to ensure a new module in
  # this directory does not choose its own hosts.
  testCaelestiaModulesMentionSharedTargeting = {
    expr = map relative (builtins.filter (
      file: file != stack + "/default.nix" && !(usesSharedTargeting file)
    ) (nixFiles stack));
    expected = [];
  };
}
