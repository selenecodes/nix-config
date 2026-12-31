{
  lib,
  hosts,
}:
lib.mapAttrs (_: host: let
  inherit (host.config.home-manager.users.selene.programs.codex) settings profiles;
in {
  # Codex signs in with ChatGPT, unless it is started with `--profile bifrost`.
  testGatewayIsOptIn = {
    expr = {
      default = settings.model_provider or null;
      profile = profiles.bifrost.model_provider;
      url = settings.model_providers.bifrost.base_url;
    };
    expected = {
      default = null;
      profile = "bifrost";
      url = "http://127.0.0.1:4000/v1";
    };
  };
})
hosts
