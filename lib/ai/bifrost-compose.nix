{lib}: let
  catalog = import ./. {inherit lib;};
  upstream = builtins.fromJSON (builtins.readFile ../../docker/stacks/bifrost/docker/bifrost/config.json);
  azure = catalog.bifrost.providers.azure;
  azureModels = (builtins.head (builtins.filter (provider: provider.name == "azure") catalog.providers)).models;
  keys = map (key:
    key
    // {
      models = map (name: catalog.models.${name}.providerModel) key.models;
      aliases = builtins.listToAttrs (map (model: {
        name = model.providerModel;
        value =
          if model.name == model.providerModel
          then model.name
          else {
            model_id = model.providerModel;
            model_name = model.name;
          };
      }) (builtins.filter (model: builtins.elem model.name key.models) azureModels));
    })
  azure.keys;
in
  upstream
  // {
    providers.azure = azure // {inherit keys;};
  }
