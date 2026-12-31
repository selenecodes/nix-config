{
  lib,
  self,
  hosts,
  includeSystemEvaluation,
}: let
  nixosNames = builtins.attrNames self.nixosConfigurations;
  darwinNames = builtins.attrNames self.darwinConfigurations;
in
  {
    testHasNixosOutputs = {
      expr = nixosNames != [];
      expected = true;
    };
    testHasDarwinOutputs = {
      expr = darwinNames != [];
      expected = true;
    };
    testOutputNamesAreGloballyUnique = {
      expr = lib.intersectLists nixosNames darwinNames;
      expected = [];
    };
  }
  // lib.optionalAttrs includeSystemEvaluation {
    # Computing the store path of a whole system evaluates every module of that host, without
    # building anything. It fails on a type error, a failed assertion, or a package that does not
    # exist on the platform. A module that only installs a package therefore needs no own test.
    systems =
      lib.mapAttrs (_: host: {
        testSystemEvaluates = {
          expr = builtins.isString host.config.system.build.toplevel.drvPath;
          expected = true;
        };
      })
      hosts;
  }
