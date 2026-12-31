{forHosts}:
forHosts "all" ({home, ...}: {
  # This test tests claude activation to ensure the configured model is available from the CLI.
  testHomeManagerEnablesClaudeCode = {
    expr = home.programs.claude-code.enable;
    expected = true;
  };
  # This test tests gateway environment variables to ensure static keys cannot override OAuth.
  testClaudeUsesLocalGatewayWithoutStaticCredentials = {
    expr = let
      inherit (home.programs.claude-code.settings) env;
    in {
      url = env.ANTHROPIC_BASE_URL;
      staticAuth = env ? ANTHROPIC_AUTH_TOKEN || env ? ANTHROPIC_API_KEY;
    };
    expected = {
      url = "http://127.0.0.1:4000/anthropic";
      staticAuth = false;
    };
  };
})
