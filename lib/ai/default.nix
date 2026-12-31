{lib}: let
  providers = [
    (import ./basalt {inherit lib;})
  ];
  allModels = lib.concatMap (provider: provider.models) providers;
  routableModels =
    lib.concatMap (provider:
      if provider.local
      then [provider.activeModel]
      else provider.models)
    providers;
in {
  inherit providers allModels routableModels;
  models = builtins.listToAttrs (map (model: {
      inherit (model) name;
      value = model;
    })
    allModels);
  bifrost.providers = builtins.listToAttrs (map (provider: {
      inherit (provider) name;
      value = provider.bifrost;
    })
    providers);
  basalt.activeModel = (lib.findFirst (provider: provider.name == "basalt") null providers).activeModel;
}
