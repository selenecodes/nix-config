{lib}: let
  select = targets: target: let
    evaluation = lib.evalModules {
      modules = [
        ../../modules/framework/modules.nix
        {
          options = {
            nixos.configurations = lib.mkOption {
              type = lib.types.attrsOf (lib.types.submodule {});
              description = "Fixture host names for target resolution.";
            };
            darwin.configurations = lib.mkOption {
              type = lib.types.attrsOf (lib.types.submodule {});
              description = "Fixture host names for target resolution.";
            };
          };
          config = {
            nixos.configurations = {
              gayming = {};
              rwslaptop = {};
            };
            darwin.configurations.studio = {};
            repository.features = [
              {
                nixos = {
                  inherit targets;
                  module = {};
                };
              }
            ];
          };
        }
      ];
    };
  in
    builtins.length (evaluation._module.args.featureIndex target).nixos;
in {
  # This test tests blank host names to ensure malformed targets fail during option validation.
  testFeatureRejectsWhitespaceOnlyTarget = {
    expr = select [" "] "gayming";
    expectedError.msg = "non-empty string";
  };
  # This test tests explicit inclusion to ensure the named host receives exactly one module.
  testExplicitTargetMatches = {
    expr = select ["gayming"] "gayming";
    expected = 1;
  };
  # This test tests explicit exclusion to ensure host-specific settings stay isolated.
  testExplicitTargetDoesNotLeak = {
    expr = select ["gayming"] "rwslaptop";
    expected = 0;
  };
  # This test tests desktop wildcard expansion to ensure shared features reach the desktop.
  testWildcardMatchesGayming = {
    expr = select ["*"] "gayming";
    expected = 1;
  };
  # This test tests laptop wildcard expansion to ensure shared features reach mobile systems.
  testWildcardMatchesLaptop = {
    expr = select ["*"] "rwslaptop";
    expected = 1;
  };
  # This test tests an empty target list to ensure a feature cannot silently reach no hosts.
  testRejectsEmptyTargets = {
    expr = select [] "gayming";
    expectedError = {
      type = "ThrownError";
      msg = "targets must not be empty";
    };
  };
  # This test tests repeated targets to ensure a host cannot appear twice in one facet.
  testRejectsDuplicateTargets = {
    expr = select ["gayming" "gayming"] "gayming";
    expectedError = {
      type = "ThrownError";
      msg = "targets must not contain duplicates";
    };
  };
  # This test tests mixed wildcard targeting to ensure explicit restrictions cannot be overridden
  # by a wildcard.
  testRejectsMixedWildcard = {
    expr = select ["*" "gayming"] "gayming";
    expectedError = {
      type = "ThrownError";
      msg = "targets must not combine";
    };
  };
  # This test tests a cross-platform target to ensure Darwin names cannot select Linux modules.
  testRejectsWrongPlatform = {
    expr = select ["studio"] "gayming";
    expectedError = {
      type = "ThrownError";
      msg = "unknown targets: studio";
    };
  };
  # This test tests an unregistered host to ensure misspelled hosts fail during evaluation.
  testRejectsUnknownTarget = {
    expr = select ["unknown"] "gayming";
    expectedError = {
      type = "ThrownError";
      msg = "unknown targets: unknown";
    };
  };
}
