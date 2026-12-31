{
  lib,
  files,
  paths,
}: let
  expected = paths ../../modules ++ map (file: "lib/${file}") (paths ../../lib);
  mirrored = builtins.filter (file: !(lib.any (dir: lib.hasPrefix "${dir}/" file) ["integration" "repository" "vm" "installer" "python"])) files;
in {
  # This test tests source coverage to ensure new modules and libraries cannot skip their suites.
  testEveryModuleAndLibraryHasMatchingTests = {
    expr = lib.subtractLists mirrored expected;
    expected = [];
  };
  # This test tests ownership to ensure renames cannot leave stale suites behind.
  testMirroredSuitesHaveMatchingSources = {
    expr = lib.subtractLists expected mirrored;
    expected = [];
  };
}
