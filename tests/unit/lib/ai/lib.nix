{lib}: let
  ai = import ../../../../lib/ai/lib.nix {inherit lib;};
in {
  model = let
    model = {
      name = "test-model";
      providerModel = "provider-model";
      displayName = "Test model";
      capabilities = {
        reasoning = false;
        toolCall = false;
      };
      limits = {
        context = 100;
        output = 10;
      };
    };
    reject = input: message: {
      expr = (ai.mkAiModel input).name;
      expectedError = {
        type = "ThrownError";
        msg = message;
      };
    };
    wrongTypes = {
      Integer = 1;
      Float = 1.5;
      Boolean = false;
      List = [];
      Attrs = {};
    };
  in {
    requiredStrings = lib.genAttrs ["name" "providerModel"] (field: {
      testRejectsMissing = reject (builtins.removeAttrs model [field]) "AI definition requires model[.]${field}";
      testRejectsNull = reject (model // {${field} = null;}) "AI definition requires model[.]${field}";
      testRejectsEmpty = {
        expr = (ai.mkAiModel (model // {${field} = "";})).name;
        expectedError.type = "AssertionError";
      };
      testAcceptsWhitespace = {
        expr = (ai.mkAiModel (model // {${field} = " \t";})).${field};
        expected = " \t";
      };
      wrongTypes =
        lib.mapAttrs' (name: value:
          lib.nameValuePair "testRejects${name}" (
            reject (model // {${field} = value;}) "model[.]${field} to be a string"
          ))
        wrongTypes;
    });

    containers = lib.genAttrs ["capabilities" "limits"] (field: {
      testAcceptsMissing = {
        expr = (ai.mkAiModel (builtins.removeAttrs model [field])).name;
        expected = "test-model";
      };
      invalidValues = lib.mapAttrs' (name: value:
        lib.nameValuePair "testRejects${name}" (
          reject (model // {${field} = value;}) "requires ${field} to be an attribute set"
        )) {
        Null = null;
        String = "invalid";
        List = [];
        Integer = 1;
        Boolean = false;
      };
    });

    displayName = {
      testAcceptsMissing = {
        expr = (ai.mkAiModel (builtins.removeAttrs model ["displayName"])).name;
        expected = "test-model";
      };
      testRejectsNull = reject (model // {displayName = null;}) "requires model[.]displayName";
      testRejectsWrongType = reject (model // {displayName = false;}) "model[.]displayName to be a string";
    };
    testAcceptsDiscoveryOnlyModel = {
      expr =
        (ai.mkAiModel {
          name = "alias";
          providerModel = "upstream";
        }).name;
      expected = "alias";
    };

    capabilities = lib.genAttrs ["reasoning" "toolCall"] (field: {
      testRejectsMissing = reject (model
        // {
          capabilities = builtins.removeAttrs model.capabilities [field];
        }) "model[.]capabilities[.]${field} to be a boolean";
      validValues = lib.mapAttrs' (name: value:
        lib.nameValuePair "testAccepts${name}" {
          expr =
            (ai.mkAiModel (model
              // {
                capabilities = model.capabilities // {${field} = value;};
              })).capabilities.${
              field
            };
          expected = value;
        }) {
        True = true;
        False = false;
      };
      invalidValues = lib.mapAttrs' (name: value:
        lib.nameValuePair "testRejects${name}" (
          reject (model
            // {
              capabilities = model.capabilities // {${field} = value;};
            }) "model[.]capabilities[.]${field} to be a boolean"
        )) {
        Null = null;
        String = "false";
        Integer = 0;
        List = [];
        Attrs = {};
      };
    });

    limits = lib.genAttrs ["context" "output"] (field: {
      testRejectsMissing = reject (model
        // {
          limits = builtins.removeAttrs model.limits [field];
        }) "model[.]limits[.]${field} to be a positive integer";
      testAcceptsPositiveInteger = {
        expr =
          (ai.mkAiModel (model
            // {
              limits = model.limits // {${field} = 1;};
            })).limits.${
            field
          };
        expected = 1;
      };
      invalidValues = lib.mapAttrs' (name: value:
        lib.nameValuePair "testRejects${name}" (
          reject (model
            // {
              limits = model.limits // {${field} = value;};
            }) "model[.]limits[.]${field} to be a positive integer"
        )) {
        Null = null;
        Zero = 0;
        Negative = -1;
        Float = 1.5;
        String = "1";
        Boolean = true;
        List = [];
        Attrs = {};
      };
    });

    reasoningEfforts = {
      validValues = lib.mapAttrs' (name: value:
        lib.nameValuePair "testAccepts${name}" {
          expr = (ai.mkAiModel (model // {reasoningEfforts = value;})).reasoningEfforts;
          expected = value;
        }) {
        EmptyList = [];
        Strings = ["low" "high"];
        EmptyString = [""];
      };
      invalidValues = lib.mapAttrs' (name: value:
        lib.nameValuePair "testRejects${name}" (
          reject (model // {reasoningEfforts = value;}) "reasoningEfforts must be a list of strings"
        )) {
        Null = null;
        String = "high";
        Attrs = {};
        Integer = 1;
        MixedList = ["high" 1];
        NullElement = [null];
      };
    };

    basalt = {
      validValues = lib.mapAttrs' (name: value:
        lib.nameValuePair "testAccepts${name}" {
          expr = (ai.mkAiModel (model // {basalt = value;})).basalt;
          expected = value;
        }) {
        Null = null;
        EmptyArgs = {args = [];};
        StringArgs = {args = ["--kv" "int8"];};
        UntypedArgs = {args = [1 null];};
      };
      invalidValues = lib.mapAttrs' (name: value:
        lib.nameValuePair "testRejects${name}" (
          reject (model // {basalt = value;}) "basalt[.]args must be a list"
        )) {
        String = "invalid";
        List = [];
        Integer = 1;
        MissingArgs = {};
        NullArgs = {args = null;};
        StringArgs = {args = "invalid";};
      };
    };

    testDefaultsOptionalFields = {
      expr = let
        result = ai.mkAiModel model;
      in {
        inherit (result) cost reasoningEfforts basalt;
      };
      expected = {
        cost = null;
        reasoningEfforts = null;
        basalt = null;
      };
    };
    testReportsMissingNameBeforeMissingCapabilities = reject (
      builtins.removeAttrs model ["name" "capabilities"]
    ) "requires model[.]name";
    testReportsCapabilitiesBeforeLimits = reject (
      model
      // {
        capabilities = null;
        limits = null;
      }
    ) "requires capabilities to be an attribute set";
    testPreservesSuppliedAndExtraFields = {
      expr = let
        result = ai.mkAiModel (model
          // {
            cost = {
              input = 2;
              output = 3;
            };
            extra = "kept";
          });
      in {
        inherit (result) name providerModel displayName cost extra;
      };
      expected = {
        name = "test-model";
        providerModel = "provider-model";
        displayName = "Test model";
        cost = {
          input = 2;
          output = 3;
        };
        extra = "kept";
      };
    };
  };
  provider = let
    provider = {
      name = "test-provider";
      models = ["first" "second"];
      bifrost = {keys = [];};
    };
    reject = input: message: {
      expr = (ai.mkAiProvider input).name;
      expectedError = {
        type = "ThrownError";
        msg = message;
      };
    };
  in {
    name = {
      testRejectsMissing = reject (builtins.removeAttrs provider ["name"]) "requires provider[.]name";
      testRejectsNull = reject (provider // {name = null;}) "requires provider[.]name";
      testRejectsEmpty = {
        expr = (ai.mkAiProvider (provider // {name = "";})).name;
        expectedError.type = "AssertionError";
      };
      testAcceptsWhitespace = {
        expr = (ai.mkAiProvider (provider // {name = " \t";})).name;
        expected = " \t";
      };
      wrongTypes = lib.mapAttrs' (name: value:
        lib.nameValuePair "testRejects${name}" (
          reject (provider // {name = value;}) "provider[.]name to be a string"
        )) {
        Integer = 1;
        Float = 1.5;
        Boolean = false;
        List = [];
        Attrs = {};
      };
    };

    models = {
      testRejectsMissing = reject (builtins.removeAttrs provider ["models"]) "AI provider test-provider requires models";
      invalidValues = lib.mapAttrs' (name: value:
        lib.nameValuePair "testRejects${name}" (
          reject (provider // {models = value;}) "AI provider test-provider requires models"
        )) {
        Null = null;
        EmptyList = [];
        String = "model";
        Integer = 1;
        Boolean = true;
        Attrs = {};
      };
      testPreservesModelList = {
        expr = (ai.mkAiProvider provider).models;
        expected = ["first" "second"];
      };
      testDoesNotConstrainModelElementTypes = {
        expr = (ai.mkAiProvider (provider // {models = [1];})).models;
        expected = [1];
      };
    };

    bifrost = {
      testRejectsMissing = reject (builtins.removeAttrs provider ["bifrost"]) "provider[.]bifrost to be an attribute set";
      testRejectsEmpty = {
        expr = (ai.mkAiProvider (provider // {bifrost = {};})).name;
        expectedError.type = "AssertionError";
      };
      invalidValues = lib.mapAttrs' (name: value:
        lib.nameValuePair "testRejects${name}" (
          reject (provider // {bifrost = value;}) "provider[.]bifrost to be an attribute set"
        )) {
        Null = null;
        String = "invalid";
        List = [];
        Integer = 1;
        Boolean = false;
      };
      testPreservesSettings = {
        expr = (ai.mkAiProvider provider).bifrost;
        expected = {keys = [];};
      };
    };

    local = {
      testDefaultsToRemote = {
        expr = (ai.mkAiProvider provider).local;
        expected = false;
      };
      testAcceptsFalse = {
        expr = (ai.mkAiProvider (provider // {local = false;})).local;
        expected = false;
      };
      invalidValues = lib.mapAttrs' (name: value:
        lib.nameValuePair "testRejects${name}" (
          reject (provider // {local = value;}) "provider[.]local to be a boolean"
        )) {
        Null = null;
        String = "false";
        Integer = 0;
        List = [];
        Attrs = {};
      };
    };

    activeModel = {
      testDefaultsToNullForRemote = {
        expr = (ai.mkAiProvider provider).activeModel;
        expected = null;
      };
      testRemoteMaySpecifyUnregisteredModel = {
        expr = (ai.mkAiProvider (provider // {activeModel = "other";})).activeModel;
        expected = "other";
      };
      testRejectsMissingForLocal = reject (provider // {local = true;}) "Local AI provider test-provider requires activeModel";
      testRejectsNullForLocal = reject (provider
        // {
          local = true;
          activeModel = null;
        }) "Local AI provider test-provider requires activeModel";
      testRejectsUnregisteredForLocal = reject (provider
        // {
          local = true;
          activeModel = "other";
        }) "activeModel must be registered";
      testAcceptsRegisteredLocalModel = {
        expr = let
          result = ai.mkAiProvider (provider
            // {
              local = true;
              activeModel = "second";
            });
        in {
          inherit (result) local activeModel;
        };
        expected = {
          local = true;
          activeModel = "second";
        };
      };
    };

    testPreservesExtraFields = {
      expr = (ai.mkAiProvider (provider // {extra = "kept";})).extra;
      expected = "kept";
    };
    testReportsModelsBeforeBifrost = reject (
      provider
      // {
        models = [];
        bifrost = null;
      }
    ) "AI provider test-provider requires models";
  };
}
