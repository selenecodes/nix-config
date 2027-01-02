{lib}: let
  select = targets: target: let
    evaluation = lib.evalModules {
      modules = [
        ../../../../modules/framework/modules.nix
        {
          options = {
            nixos.configurations = lib.mkOption {type = lib.types.attrs;};
            darwin.configurations = lib.mkOption {type = lib.types.attrs;};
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
        ({featureIndex, ...}: {
          options.result = lib.mkOption {type = lib.types.anything;};
          config.result = (featureIndex target).nixos;
        })
      ];
    };
  in
    builtins.length evaluation.config.result;
in {
  # This test tests a feature with one target, on that host to ensure a host receives the features
  # that name it.
  testFeatureIsSelectedForItsTarget = {
    expr = select ["gayming"] "gayming";
    expected = 1;
  };
  # This test tests a feature with one target, on another host to ensure the configuration of one host
  # does not leak into another.
  testFeatureIsNotSelectedForOtherHost = {
    expr = select ["gayming"] "rwslaptop";
    expected = 0;
  };
  # This test tests a feature for every host, on gayming to ensure the wildcard includes this host.
  testWildcardFeatureIsSelectedForGayming = {
    expr = select ["*"] "gayming";
    expected = 1;
  };
  # This test tests a feature for every host, on rwslaptop to ensure the wildcard does not stop at the
  # first host.
  testWildcardFeatureIsSelectedForLaptop = {
    expr = select ["*"] "rwslaptop";
    expected = 1;
  };
  # This test tests a feature with an empty list of targets to ensure a feature is never silently
  # unused.
  testFeatureIsRejectedWithoutTargets = {
    expr = select [] "gayming";
    expectedError = {
      type = "ThrownError";
      msg = "targets must not be empty";
    };
  };
  # This test tests a feature that names the same host twice to ensure a module is never added twice
  # to one host.
  testFeatureIsRejectedWithDuplicateTargets = {
    expr = select ["gayming" "gayming"] "gayming";
    expectedError = {
      type = "ThrownError";
      msg = "targets must not contain duplicates";
    };
  };
  # This test tests a feature that combines the wildcard with a host name to ensure it is clear
  # whether the feature is for every host or for some.
  testFeatureIsRejectedWhenMixingWildcardAndHost = {
    expr = select ["*" "gayming"] "gayming";
    expectedError = {
      type = "ThrownError";
      msg = "targets must not combine";
    };
  };
  # This test tests a NixOS feature that names a nix-darwin host to ensure a feature for the wrong
  # platform is an error instead of being ignored.
  testNixosFeatureIsRejectedForDarwinHost = {
    expr = select ["studio"] "gayming";
    expectedError = {
      type = "ThrownError";
      msg = "unknown targets: studio";
    };
  };
  # This test tests a feature that names a host that does not exist to ensure a typing mistake in a
  # host name is an error instead of being ignored.
  testFeatureIsRejectedForUnknownHost = {
    expr = select ["unknown"] "gayming";
    expectedError = {
      type = "ThrownError";
      msg = "unknown targets: unknown";
    };
  };
}
