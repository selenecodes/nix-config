{
  lib,
  self,
  includeSystemEvaluation ? true,
  evaluationSystem ? null,
}: let
  paths = root:
    map (file: lib.removePrefix "${toString root}/" (toString file))
    (builtins.filter (file: lib.hasSuffix ".nix" (toString file)) (lib.filesystem.listFilesRecursive root));
  files = paths ../tests;
  suites = builtins.filter (file: !(lib.hasPrefix "vm/" file)) files;
  linux = self.nixosConfigurations;
  darwin = self.darwinConfigurations;
  hosts = linux // darwin;
  nativeHosts = lib.filterAttrs (_: host: evaluationSystem == null || host.pkgs.stdenv.hostPlatform.system == evaluationSystem);
  byPlatform = {
    inherit linux darwin;
    all = hosts;
  };
  foreignHosts = lib.subtractLists (builtins.attrNames (nativeHosts hosts)) (builtins.attrNames hosts);
  forHosts = file: selection: check: let
    selected =
      if builtins.isList selection
      then selection
      else builtins.attrNames byPlatform.${selection};
  in
    lib.genAttrs selected (name: let
      host = hosts.${name};
      inherit (host) config pkgs;
      home = config.home-manager.users.${config.myConfig.user.name};
    in
      check {
        inherit host config pkgs home name;
        # Inspect the contribution of a single Home Manager facet. Forcing every
        # package in the merged profile also builds unrelated desktop themes.
        homeContribution = let
          source = import (../modules + "/${file}") {
            inherit lib;
            inherit (self) inputs;
          };
          facet =
            (lib.findSingle (feature: feature ? homeManager)
              (throw "Missing Home Manager facet in ${file}")
              (throw "Test the merged Home Manager profile for multiple facets in ${file}")
              source.repository.features).homeManager;
        in
          if builtins.elem "*" facet.targets || builtins.elem name facet.targets
          then
            (lib.toFunction facet.module) {
              inherit lib pkgs;
              inherit (config.home-manager.extraSpecialArgs) pkgsStable;
            }
          else {};
        darwin = darwin ? ${name};
        hasPackage = package: packages: lib.any (p: lib.getName p == lib.getName package && p.outPath == package.outPath) packages;
        hasCask = cask: lib.any (entry: entry.name == cask) config.homebrew.casks;
      });
  args = {
    linuxHosts = linux;
    inherit lib self nativeHosts includeSystemEvaluation files paths;
  };
  # Check every suite before filtering. Walking the shape never forces expr.
  validName = key:
    builtins.match "test[A-Z][a-zA-Z0-9]+" key
    != null
    && !(builtins.elem key ["testDefault" "testConfig" "testEnabled" "testWorks" "testRegression" "testModule"]);
  validate = path: group:
    assert lib.assertMsg (builtins.isAttrs group && group != {}) "Empty or malformed test group: ${path}";
      lib.all (key: let
        child = group.${key};
        id = "${path}.${key}";
      in
        if child ? expr || child ? expected || child ? expectedError
        then lib.assertMsg (validName key && child ? expr && (child ? expected != child ? expectedError)) "Invalid test: ${id}"
        else assert lib.assertMsg (!(lib.hasInfix "." key || lib.hasPrefix "test" key)) "Ambiguous test group: ${id}"; validate id child) (builtins.attrNames group);
  load = file: let
    suite = import (../tests + "/${file}");
    group = suite (builtins.intersectAttrs (builtins.functionArgs suite) (args // {forHosts = forHosts file;}));
  in
    assert validate file group;
      if builtins.functionArgs suite ? linuxHosts && nativeHosts linux == {}
      then {}
      else builtins.removeAttrs group foreignHosts;
  keyFor = file: lib.replaceStrings ["/" "."] ["-" "-"] (lib.removeSuffix ".nix" file);
in
  assert lib.assertMsg (lib.all (file: !(lib.hasPrefix "test" (keyFor file))) suites) "nix-unit reserves the test prefix for leaves";
  assert lib.assertMsg (lib.allUnique (map keyFor suites)) "Duplicate test suite identifiers";
    builtins.listToAttrs (map (file: lib.nameValuePair (keyFor file) (load file)) suites)
