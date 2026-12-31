{lib}: let
  ai = import ../../../lib/ai/lib.nix {inherit lib;};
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
      # This test tests absent model identifiers to ensure catalog lookup keys remain usable.
      testModelRejectsMissingIdentifier = reject (builtins.removeAttrs model [field]) "AI definition requires model[.]${field}";
      # This test tests null model identifiers to ensure catalog lookup keys remain usable.
      testModelIdentifierRejectsNull = reject (model // {${field} = null;}) "AI definition requires model[.]${field}";
      # This test tests empty model identifiers to ensure catalog lookup keys remain usable.
      testModelIdentifierRejectsEmpty = {
        expr = (ai.mkAiModel (model // {${field} = "";})).name;
        expectedError.type = "AssertionError";
      };
      # This test tests whitespace identifiers to ensure the validator preserves the supplied text
      # without trimming.
      testModelIdentifierAcceptsWhitespace = {
        expr = (ai.mkAiModel (model // {${field} = " \t";})).${field};
        expected = " \t";
      };
      wrongTypes = lib.mapAttrs' (name: value:
        # This test tests non-string identifiers to ensure catalog lookup keys remain usable.
          lib.nameValuePair "testModelIdentifierRejects${name}" (
            reject (model // {${field} = value;}) "model[.]${field} to be a string"
          ))
      wrongTypes;
    });

    containers = lib.genAttrs ["capabilities" "limits"] (field: {
      # This test tests omitted metadata groups to ensure discovery entries can omit structured
      # metadata but cannot supply malformed records.
      testModelAllowsOmittedMetadata = {
        expr = (ai.mkAiModel (builtins.removeAttrs model [field])).name;
        expected = "test-model";
      };
      invalidValues = lib.mapAttrs' (name: value:
        # This test tests malformed metadata groups to ensure discovery entries can omit
        # structured metadata but cannot supply malformed records.
          lib.nameValuePair "testModelMetadataRejects${name}" (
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
      # This test tests an omitted display name to ensure clients can distinguish omitted labels
      # from invalid ones.
      testModelDisplayNameAcceptsMissing = {
        expr = (ai.mkAiModel (builtins.removeAttrs model ["displayName"])).name;
        expected = "test-model";
      };
      # This test tests an explicit null label to ensure clients can distinguish omitted labels
      # from invalid ones.
      testModelDisplayNameRejectsNull = reject (model // {displayName = null;}) "requires model[.]displayName";
      # This test tests a non-string label to ensure clients can distinguish omitted labels from
      # invalid ones.
      testModelDisplayNameRejectsWrongType = reject (model // {displayName = false;}) "model[.]displayName to be a string";
    };
    # This test tests minimal model registration to ensure discovery does not require inference
    # metadata.
    testModelAcceptsDiscoveryOnlyModel = {
      expr =
        (ai.mkAiModel {
          name = "alias";
          providerModel = "upstream";
        }).name;
      expected = "alias";
    };

    capabilities = lib.genAttrs ["reasoning" "toolCall"] (field: {
      # This test tests missing capability flags to ensure clients receive explicit support flags.
      testModelRejectsMissingCapability = reject (model
        // {
          capabilities = builtins.removeAttrs model.capabilities [field];
        }) "model[.]capabilities[.]${field} to be a boolean";
      validValues = lib.mapAttrs' (name: value:
        # This test tests both boolean states to ensure clients receive explicit support flags.
          lib.nameValuePair "testModelCapabilityAccepts${name}" {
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
        # This test tests non-boolean flags to ensure clients receive explicit support flags.
          lib.nameValuePair "testModelCapabilityRejects${name}" (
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
      # This test tests incomplete limit records to ensure token budgets are positive whole
      # numbers.
      testModelRejectsMissingTokenLimit = reject (model
        // {
          limits = builtins.removeAttrs model.limits [field];
        }) "model[.]limits[.]${field} to be a positive integer";
      # This test tests a one-token limit to ensure token budgets are positive whole numbers.
      testTokenLimitAcceptsPositiveInteger = {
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
        # This test tests invalid token limits to ensure token budgets are positive whole numbers.
          lib.nameValuePair "testTokenLimitRejects${name}" (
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
        # This test tests reasoning level lists to ensure clients receive a list of selectable
        # levels.
          lib.nameValuePair "testReasoningEffortListAccepts${name}" {
            expr = (ai.mkAiModel (model // {reasoningEfforts = value;})).reasoningEfforts;
            expected = value;
          }) {
        EmptyList = [];
        Strings = ["low" "high"];
        EmptyString = [""];
      };
      invalidValues = lib.mapAttrs' (name: value:
        # This test tests malformed reasoning levels to ensure clients receive a list of
        # selectable levels.
          lib.nameValuePair "testReasoningEffortListRejects${name}" (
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
        # This test tests optional Basalt arguments to ensure the list shape is checked without
        # restricting element types.
          lib.nameValuePair "testBasaltArgumentsAccepts${name}" {
            expr = (ai.mkAiModel (model // {basalt = value;})).basalt;
            expected = value;
          }) {
        Null = null;
        EmptyArgs = {args = [];};
        StringArgs = {args = ["--kv" "int8"];};
        UntypedArgs = {args = [1 null];};
      };
      invalidValues = lib.mapAttrs' (name: value:
        # This test tests malformed argument records to ensure the launcher receives a list of
        # arguments.
          lib.nameValuePair "testBasaltArgumentsRejects${name}" (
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

    # This test tests model defaults to ensure absent costs and serving options remain
    # distinguishable from zero values.
    testModelDefaultsOptionalFields = {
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
    # This test tests missing name precedence to ensure validation reports the first actionable
    # field.
    testModelReportsMissingNameBeforeMissingCapabilities = reject (
      builtins.removeAttrs model ["name" "capabilities"]
    ) "requires model[.]name";
    # This test tests capability error precedence to ensure validation reports the first
    # actionable field.
    testModelReportsCapabilitiesBeforeLimits = reject (
      model
      // {
        capabilities = null;
        limits = null;
      }
    ) "requires capabilities to be an attribute set";
    # This test tests model extension fields to ensure catalog consumers retain the documented
    # model and provider fields.
    testModelPreservesSuppliedAndExtraFields = {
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
      # This test tests an absent provider name to ensure provider lookup has a string identifier.
      testProviderNameRejectsMissing = reject (builtins.removeAttrs provider ["name"]) "requires provider[.]name";
      # This test tests a null provider name to ensure provider lookup has a string identifier.
      testProviderNameRejectsNull = reject (provider // {name = null;}) "requires provider[.]name";
      # This test tests an empty provider name to ensure provider lookup has a string identifier.
      testProviderNameRejectsEmpty = {
        expr = (ai.mkAiProvider (provider // {name = "";})).name;
        expectedError.type = "AssertionError";
      };
      # This test tests whitespace in provider names to ensure the validator preserves the
      # supplied text without trimming.
      testProviderNameAcceptsWhitespace = {
        expr = (ai.mkAiProvider (provider // {name = " \t";})).name;
        expected = " \t";
      };
      wrongTypes = lib.mapAttrs' (name: value:
        # This test tests non-string provider names to ensure provider lookup has a string
        # identifier.
          lib.nameValuePair "testProviderNameRejects${name}" (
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
      # This test tests an omitted model list to ensure provider registration retains its model
      # collection.
      testProviderModelListRejectsMissing = reject (builtins.removeAttrs provider ["models"]) "AI provider test-provider requires models";
      invalidValues = lib.mapAttrs' (name: value:
        # This test tests invalid provider model lists to ensure provider registration retains its
        # model collection.
          lib.nameValuePair "testProviderModelListRejects${name}" (
            reject (provider // {models = value;}) "AI provider test-provider requires models"
          )) {
        Null = null;
        EmptyList = [];
        String = "model";
        Integer = 1;
        Boolean = true;
        Attrs = {};
      };
      # This test tests model ordering to ensure provider registration retains its model
      # collection.
      testProviderPreservesModelOrder = {
        expr = (ai.mkAiProvider provider).models;
        expected = ["first" "second"];
      };
      # This test tests heterogeneous model entries to ensure providers can carry model records as
      # well as names.
      testProviderModelListDoesNotConstrainModelElementTypes = {
        expr = (ai.mkAiProvider (provider // {models = [1];})).models;
        expected = [1];
      };
    };

    bifrost = {
      # This test tests missing Bifrost settings to ensure gateway settings remain structured.
      testProviderBifrostRejectsMissing = reject (builtins.removeAttrs provider ["bifrost"]) "provider[.]bifrost to be an attribute set";
      # This test tests an empty gateway record to ensure gateway settings remain structured.
      testProviderBifrostRejectsEmpty = {
        expr = (ai.mkAiProvider (provider // {bifrost = {};})).name;
        expectedError.type = "AssertionError";
      };
      invalidValues = lib.mapAttrs' (name: value:
        # This test tests non-record gateway settings to ensure gateway settings remain
        # structured.
          lib.nameValuePair "testProviderBifrostRejects${name}" (
            reject (provider // {bifrost = value;}) "provider[.]bifrost to be an attribute set"
          )) {
        Null = null;
        String = "invalid";
        List = [];
        Integer = 1;
        Boolean = false;
      };
      # This test tests provider-specific settings to ensure gateway settings remain structured.
      testProviderBifrostPreservesSettings = {
        expr = (ai.mkAiProvider provider).bifrost;
        expected = {keys = [];};
      };
    };

    local = {
      # This test tests omitted locality to ensure only explicit local providers require active
      # weights.
      testProviderLocalityDefaultsToRemote = {
        expr = (ai.mkAiProvider provider).local;
        expected = false;
      };
      # This test tests explicit remote selection to ensure only explicit local providers require
      # active weights.
      testProviderLocalityAcceptsFalse = {
        expr = (ai.mkAiProvider (provider // {local = false;})).local;
        expected = false;
      };
      invalidValues = lib.mapAttrs' (name: value:
        # This test tests non-boolean locality to ensure only explicit local providers require
        # active weights.
          lib.nameValuePair "testProviderLocalityRejects${name}" (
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
      # This test tests remote model defaults to ensure local routing selects registered weights.
      testProviderActiveModelDefaultsToNullForRemote = {
        expr = (ai.mkAiProvider provider).activeModel;
        expected = null;
      };
      # This test tests remote catalog independence to ensure remote providers may delegate model
      # discovery upstream.
      testRemoteProviderMaySpecifyUnregisteredModel = {
        expr = (ai.mkAiProvider (provider // {activeModel = "other";})).activeModel;
        expected = "other";
      };
      # This test tests a missing local default to ensure local routing selects registered
      # weights.
      testProviderActiveModelRejectsMissingForLocal = reject (provider // {local = true;}) "Local AI provider test-provider requires activeModel";
      # This test tests a null local default to ensure local routing selects registered weights.
      testProviderActiveModelRejectsNullForLocal = reject (provider
        // {
          local = true;
          activeModel = null;
        }) "Local AI provider test-provider requires activeModel";
      # This test tests unknown local weights to ensure local routing selects registered weights.
      testProviderActiveModelRejectsUnregisteredForLocal = reject (provider
        // {
          local = true;
          activeModel = "other";
        }) "activeModel must be registered";
      # This test tests a registered local default to ensure local routing selects registered
      # weights.
      testProviderActiveModelAcceptsRegisteredLocalModel = {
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

    # This test tests provider extension fields to ensure catalog consumers retain the documented
    # model and provider fields.
    testProviderPreservesExtraFields = {
      expr = (ai.mkAiProvider (provider // {extra = "kept";})).extra;
      expected = "kept";
    };
    # This test tests provider error ordering to ensure validation reports the first actionable
    # field.
    testProviderReportsModelsBeforeBifrost = reject (
      provider
      // {
        models = [];
        bifrost = null;
      }
    ) "AI provider test-provider requires models";
  };
}
