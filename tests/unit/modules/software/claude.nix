{
  lib,
  hosts,
}:
lib.mapAttrs (_: host: let
  inherit (host.config.home-manager.users.selene.programs.claude-code.settings) env;
in {
  # A key in the environment would replace the login of the user.
  testUsesTheGatewayWithoutAKey = {
    expr = {
      url = env.ANTHROPIC_BASE_URL;
      hasKey = env ? ANTHROPIC_AUTH_TOKEN || env ? ANTHROPIC_API_KEY;
    };
    expected = {
      url = "http://127.0.0.1:4000/anthropic";
      hasKey = false;
    };
  };
})
hosts
