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
      # This test tests a model without this required string to ensure the error names the missing
      # field.
      testModelIsRejectedWhenRequiredStringIsMissing = reject (builtins.removeAttrs model [field]) "AI definition requires model[.]${field}";
      # This test tests a model with null for this required string to ensure null is treated like a
      # missing field and the error names it.
      testModelIsRejectedWhenRequiredStringIsNull = reject (model // {${field} = null;}) "AI definition requires model[.]${field}";
      # This test tests a model with an empty required string to ensure an empty name never reaches a
      # generated configuration.
      testModelIsRejectedWhenRequiredStringIsEmpty = {
        expr = (ai.mkAiModel (model // {${field} = "";})).name;
        expectedError.type = "AssertionError";
      };
      # This test tests a required string that is only whitespace to ensure the library returns it
      # unchanged, because only an empty string is refused.
      testModelAcceptsWhitespaceInRequiredString = {
        expr = (ai.mkAiModel (model // {${field} = " \t";})).${field};
        expected = " \t";
      };
      # This test tests each wrong type for this required string to ensure the error names the field
      # and the type that it needs.
      wrongTypes =
        lib.mapAttrs' (name: value:
          lib.nameValuePair "testModelIsRejectedWhenRequiredStringIs${name}" (
            reject (model // {${field} = value;}) "model[.]${field} to be a string"
          ))
        wrongTypes;
    });

    containers = lib.genAttrs ["capabilities" "limits"] (field: {
      # This test tests a model without capabilities or without limits to ensure both stay optional
      # for models whose details are discovered later.
      testModelIsAcceptedWithoutOptionalContainer = {
        expr = (ai.mkAiModel (builtins.removeAttrs model [field])).name;
        expected = "test-model";
      };
      # This test tests each wrong type for capabilities and limits to ensure the error asks for an
      # attribute set instead of failing on a field inside it.
      invalidValues = lib.mapAttrs' (name: value:
        lib.nameValuePair "testModelIsRejectedWhenContainerIs${name}" (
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
      # This test tests a model without a display name to ensure the display name stays optional.
      testModelIsAcceptedWithoutDisplayName = {
        expr = (ai.mkAiModel (builtins.removeAttrs model ["displayName"])).name;
        expected = "test-model";
      };
      # This test tests a model with null as its display name to ensure a display name that is given
      # is also a usable one.
      testModelIsRejectedWhenDisplayNameIsNull = reject (model // {displayName = null;}) "requires model[.]displayName";
      # This test tests a model with a boolean as its display name to ensure the error asks for a
      # string.
      testModelIsRejectedWhenDisplayNameIsBoolean = reject (model // {displayName = false;}) "model[.]displayName to be a string";
    };
    # This test tests a model with nothing but its two required fields to ensure models that OpenCode
    # discovers through Bifrost need no other details.
    testModelIsAcceptedWithOnlyNameAndProviderModel = {
      expr =
        (ai.mkAiModel {
          name = "alias";
          providerModel = "upstream";
        }).name;
      expected = "alias";
    };

    capabilities = lib.genAttrs ["reasoning" "toolCall"] (field: {
      # This test tests a model that lists capabilities but leaves one out to ensure a capability is
      # never silently unknown.
      testModelIsRejectedWhenCapabilityIsMissing = reject (model
        // {
          capabilities = builtins.removeAttrs model.capabilities [field];
        }) "model[.]capabilities[.]${field} to be a boolean";
      # This test tests both boolean values for each capability to ensure the value is accepted and
      # returned unchanged.
      validValues = lib.mapAttrs' (name: value:
        lib.nameValuePair "testModelAcceptsCapability${name}" {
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
      # This test tests each value that is not a boolean for each capability to ensure text or a
      # number is not mistaken for a boolean.
      invalidValues = lib.mapAttrs' (name: value:
        lib.nameValuePair "testModelIsRejectedWhenCapabilityIs${name}" (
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
      # This test tests a model that lists limits but leaves one out to ensure a limit is never
      # silently unknown.
      testModelIsRejectedWhenLimitIsMissing = reject (model
        // {
          limits = builtins.removeAttrs model.limits [field];
        }) "model[.]limits[.]${field} to be a positive integer";
      # This test tests a limit of 1, the lowest valid value to ensure the check does not refuse valid
      # limits at the boundary.
      testModelAcceptsSmallestPositiveLimit = {
        expr =
          (ai.mkAiModel (model
            // {
              limits = model.limits // {${field} = 1;};
            })).limits.${
            field
          };
        expected = 1;
      };
      # This test tests each value that is not a positive integer for each limit to ensure clients
      # never receive a limit that they cannot use.
      invalidValues = lib.mapAttrs' (name: value:
        lib.nameValuePair "testModelIsRejectedWhenLimitIs${name}" (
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
      # This test tests each valid form of the reasoning efforts to ensure the list is returned
      # unchanged, even if it or a string in it is empty.
      validValues = lib.mapAttrs' (name: value:
        lib.nameValuePair "testModelAcceptsReasoningEffortsAs${name}" {
          expr = (ai.mkAiModel (model // {reasoningEfforts = value;})).reasoningEfforts;
          expected = value;
        }) {
        EmptyList = [];
        Strings = ["low" "high"];
        EmptyString = [""];
      };
      # This test tests each value that is not a list of strings as the reasoning efforts to ensure
      # one wrong element is enough to refuse the list.
      invalidValues = lib.mapAttrs' (name: value:
        lib.nameValuePair "testModelIsRejectedWhenReasoningEffortsAre${name}" (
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
      # This test tests each valid form of the Basalt settings to ensure they are returned unchanged,
      # and the elements of args are not checked.
      validValues = lib.mapAttrs' (name: value:
        lib.nameValuePair "testModelAcceptsBasaltAs${name}" {
          expr = (ai.mkAiModel (model // {basalt = value;})).basalt;
          expected = value;
        }) {
        Null = null;
        EmptyArgs = {args = [];};
        StringArgs = {args = ["--kv" "int8"];};
        UntypedArgs = {args = [1 null];};
      };
      # This test tests each form of the Basalt settings without a list of args to ensure the error
      # explains that args must be a list.
      invalidValues = lib.mapAttrs' (name: value:
        lib.nameValuePair "testModelIsRejectedWhenBasaltIs${name}" (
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

    # This test tests a model without cost, reasoning efforts and Basalt settings to ensure other code
    # can read these fields without checking that they exist.
    testModelSetsMissingOptionalFieldsToNull = {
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
    # This test tests a model without a name and without capabilities to ensure the first error is
    # about the field that identifies the model.
    testModelReportsMissingNameBeforeMissingCapabilities = reject (
      builtins.removeAttrs model ["name" "capabilities"]
    ) "requires model[.]name";
    # This test tests a model with null for both capabilities and limits to ensure the order of the
    # errors stays predictable.
    testModelReportsInvalidCapabilitiesBeforeInvalidLimits = reject (
      model
      // {
        capabilities = null;
        limits = null;
      }
    ) "requires capabilities to be an attribute set";
    # This test tests a complete model with an extra field to ensure validation changes no value and
    # drops no field that it does not know.
    testModelKeepsSuppliedAndUnknownFields = {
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
      # This test tests a provider without a name to ensure the error names the missing field.
      testProviderIsRejectedWhenNameIsMissing = reject (builtins.removeAttrs provider ["name"]) "requires provider[.]name";
      # This test tests a provider with null as its name to ensure null is treated like a missing
      # name.
      testProviderIsRejectedWhenNameIsNull = reject (provider // {name = null;}) "requires provider[.]name";
      # This test tests a provider with an empty name to ensure an empty name never reaches a
      # generated configuration.
      testProviderIsRejectedWhenNameIsEmpty = {
        expr = (ai.mkAiProvider (provider // {name = "";})).name;
        expectedError.type = "AssertionError";
      };
      # This test tests a provider name that is only whitespace to ensure the library returns it
      # unchanged, because only an empty name is refused.
      testProviderAcceptsWhitespaceInName = {
        expr = (ai.mkAiProvider (provider // {name = " \t";})).name;
        expected = " \t";
      };
      # This test tests each wrong type for the provider name to ensure the error asks for a string.
      wrongTypes = lib.mapAttrs' (name: value:
        lib.nameValuePair "testProviderIsRejectedWhenNameIs${name}" (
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
      # This test tests a provider without models to ensure the error names the provider that has
      # nothing to offer.
      testProviderIsRejectedWhenModelsAreMissing = reject (builtins.removeAttrs provider ["models"]) "AI provider test-provider requires models";
      # This test tests each value that is not a list with at least one element as the models to
      # ensure the error names the provider that has nothing to offer.
      invalidValues = lib.mapAttrs' (name: value:
        lib.nameValuePair "testProviderIsRejectedWhenModelsAre${name}" (
          reject (provider // {models = value;}) "AI provider test-provider requires models"
        )) {
        Null = null;
        EmptyList = [];
        String = "model";
        Integer = 1;
        Boolean = true;
        Attrs = {};
      };
      # This test tests the models of a valid provider to ensure validation does not change or sort
      # the list.
      testProviderKeepsItsModelsInOrder = {
        expr = (ai.mkAiProvider provider).models;
        expected = ["first" "second"];
      };
      # This test tests a provider with a number in its list of models to ensure it is clear that only
      # the list itself is validated.
      testProviderDoesNotCheckTypesOfItsModels = {
        expr = (ai.mkAiProvider (provider // {models = [1];})).models;
        expected = [1];
      };
    };

    bifrost = {
      # This test tests a provider without Bifrost settings to ensure every provider can be used by
      # the gateway.
      testProviderIsRejectedWhenBifrostSettingsAreMissing = reject (builtins.removeAttrs provider ["bifrost"]) "provider[.]bifrost to be an attribute set";
      # This test tests a provider with empty Bifrost settings to ensure the gateway never receives a
      # provider without configuration.
      testProviderIsRejectedWhenBifrostSettingsAreEmpty = {
        expr = (ai.mkAiProvider (provider // {bifrost = {};})).name;
        expectedError.type = "AssertionError";
      };
      # This test tests each wrong type for the Bifrost settings to ensure the error asks for an
      # attribute set.
      invalidValues = lib.mapAttrs' (name: value:
        lib.nameValuePair "testProviderIsRejectedWhenBifrostSettingsAre${name}" (
          reject (provider // {bifrost = value;}) "provider[.]bifrost to be an attribute set"
        )) {
        Null = null;
        String = "invalid";
        List = [];
        Integer = 1;
        Boolean = false;
      };
      # This test tests the Bifrost settings of a valid provider to ensure the gateway receives
      # exactly what the provider defines.
      testProviderKeepsItsBifrostSettings = {
        expr = (ai.mkAiProvider provider).bifrost;
        expected = {keys = [];};
      };
    };

    local = {
      # This test tests a provider that does not say whether it is local to ensure only a provider
      # that asks for it is treated as local.
      testProviderIsRemoteByDefault = {
        expr = (ai.mkAiProvider provider).local;
        expected = false;
      };
      # This test tests a provider that sets local to false to ensure writing down the default is
      # allowed.
      testProviderAcceptsExplicitlyRemote = {
        expr = (ai.mkAiProvider (provider // {local = false;})).local;
        expected = false;
      };
      # This test tests each value that is not a boolean for local to ensure text or a number is not
      # mistaken for a boolean.
      invalidValues = lib.mapAttrs' (name: value:
        lib.nameValuePair "testProviderIsRejectedWhenLocalIs${name}" (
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
      # This test tests the active model of a remote provider that does not set one to ensure other
      # code can read the field without checking that it exists.
      testRemoteProviderHasNoActiveModelByDefault = {
        expr = (ai.mkAiProvider provider).activeModel;
        expected = null;
      };
      # This test tests a remote provider with an active model that is not in its list to ensure only
      # local providers have to register their active model.
      testRemoteProviderAcceptsUnregisteredActiveModel = {
        expr = (ai.mkAiProvider (provider // {activeModel = "other";})).activeModel;
        expected = "other";
      };
      # This test tests a local provider without an active model to ensure it is always clear which
      # model the local server loads.
      testLocalProviderIsRejectedWithoutActiveModel = reject (provider // {local = true;}) "Local AI provider test-provider requires activeModel";
      # This test tests a local provider with null as its active model to ensure null is treated like
      # a missing active model.
      testLocalProviderIsRejectedWhenActiveModelIsNull = reject (provider
        // {
          local = true;
          activeModel = null;
        }) "Local AI provider test-provider requires activeModel";
      # This test tests a local provider with an active model that is not in its list to ensure the
      # local server is never asked for an unknown model.
      testLocalProviderIsRejectedWhenActiveModelIsUnregistered = reject (provider
        // {
          local = true;
          activeModel = "other";
        }) "activeModel must be registered";
      # This test tests a local provider with an active model from its list to ensure a valid choice
      # is accepted and returned unchanged.
      testLocalProviderAcceptsRegisteredActiveModel = {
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

    # This test tests a provider with an extra field to ensure validation drops no field that it does
    # not know.
    testProviderKeepsUnknownFields = {
      expr = (ai.mkAiProvider (provider // {extra = "kept";})).extra;
      expected = "kept";
    };
    # This test tests a provider with no models and with null as its Bifrost settings to ensure the
    # order of the errors stays predictable.
    testProviderReportsInvalidModelsBeforeInvalidBifrostSettings = reject (
      provider
      // {
        models = [];
        bifrost = null;
      }
    ) "AI provider test-provider requires models";
  };
}
