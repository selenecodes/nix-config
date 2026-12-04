{lib}: let
  requireString = name: value:
    assert lib.assertMsg (value != null) "AI definition requires ${name}";
    assert value != "";
    assert lib.assertMsg (lib.types.str.check value) "AI definition requires ${name} to be a string"; true;
in {
  # Required arguments: name and providerModel. Metadata is optional when
  # OpenCode discovers it from Bifrost. If capabilities or limits are supplied,
  # both of their fields are required. Local Basalt serving still needs limits.
  #
  # Model naming:
  # - name is the stable name used by OpenCode, Bifrost, and local Basalt serving.
  # - providerModel is the provider's underlying model reference. E.g. the Azure name or the Huggingface name.
  # - displayName is a humanized name, shown in various tools such as OpenCode.
  #
  # Hosted Azure example:
  #   name = "eu/gpt-6-sol";
  #   providerModel = "gpt-6-sol";
  #   displayName = "GPT 6 Sol";
  #
  # Local Basalt example:
  #   name = "qwen4:35b-a3b";
  #   providerModel = "jesdga/Qwen4-35B-A3B-Basalt";
  #   displayName = "My local model"
  #   basalt.args = [ "--kv" "int8" ];
  mkAiModel = model: let
    capabilities = model.capabilities or null;
    limits = model.limits or null;
    basalt = model.basalt or null;
  in
    assert requireString "model.name" (model.name or null);
    assert requireString "model.providerModel" (model.providerModel or null);
    assert !(model ? displayName) || requireString "model.displayName" model.displayName;
    assert lib.assertMsg (!(model ? capabilities) || builtins.isAttrs capabilities) "AI definition requires capabilities to be an attribute set";
    assert lib.assertMsg (!(model ? capabilities) || lib.types.bool.check (capabilities.reasoning or null)) "AI definition requires model.capabilities.reasoning to be a boolean";
    assert lib.assertMsg (!(model ? capabilities) || lib.types.bool.check (capabilities.toolCall or null)) "AI definition requires model.capabilities.toolCall to be a boolean";
    assert lib.assertMsg (!(model ? limits) || builtins.isAttrs limits) "AI definition requires limits to be an attribute set";
    assert lib.assertMsg (!(model ? limits) || lib.types.ints.positive.check (limits.context or null)) "AI definition requires model.limits.context to be a positive integer";
    assert lib.assertMsg (!(model ? limits) || lib.types.ints.positive.check (limits.output or null)) "AI definition requires model.limits.output to be a positive integer";
    assert lib.assertMsg (!(model ? reasoningEfforts) || builtins.isList model.reasoningEfforts && lib.all builtins.isString model.reasoningEfforts) "AI model reasoningEfforts must be a list of strings";
    assert lib.assertMsg (basalt == null || builtins.isAttrs basalt && builtins.isList (basalt.args or null)) "AI model basalt.args must be a list when basalt is present";
      model
      // {
        cost = model.cost or null;
        reasoningEfforts = model.reasoningEfforts or null;
        inherit basalt;
      };

  mkAiProvider = provider: let
    models = provider.models or null;
    activeModel = provider.activeModel or null;
    local = provider.local or false;
  in
    assert requireString "provider.name" (provider.name or null);
    assert lib.assertMsg (builtins.isList models && models != []) "AI provider ${provider.name or "<unknown>"} requires models";
    assert lib.assertMsg (builtins.isAttrs (provider.bifrost or null)) "AI definition requires provider.bifrost to be an attribute set";
    assert provider.bifrost != {};
    assert lib.assertMsg (lib.types.bool.check local) "AI definition requires provider.local to be a boolean";
    assert lib.assertMsg (!local || activeModel != null) "Local AI provider ${provider.name} requires activeModel";
    assert lib.assertMsg (!local || lib.elem activeModel models) "Local AI provider ${provider.name} activeModel must be registered";
      provider // {inherit models activeModel local;};
}
