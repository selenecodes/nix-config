let
  topology = import ../../lib/ai/topology.nix;
in {
  repository.features = [
    {
      homeManager = {
        targets = ["*"];
        module = {
          programs.claude-code = {
            enable = true;
            settings = {
              model = "opus";
              tui = "fullscreen";
              env = {
                ANTHROPIC_BASE_URL = "${topology.bifrost.url}/anthropic";
                # Claude requires a credential; the loopback gateway disables inference auth.
                ANTHROPIC_AUTH_TOKEN = "bifrost";
                ANTHROPIC_DEFAULT_FABLE_MODEL = "azure/gpt-6.2-astra";
                ANTHROPIC_DEFAULT_OPUS_MODEL = "azure/gpt-6.2-sol";
                ANTHROPIC_DEFAULT_SONNET_MODEL = "azure/gpt-6.1-terra";
                ANTHROPIC_DEFAULT_HAIKU_MODEL = "azure/gpt-6-luna";
                CLAUDE_CODE_SUBAGENT_MODEL = "subagent";
                CLAUDE_CODE_SUBAGENT_MODEL_FORCE = "1";
                CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC = "1";
                CLAUDE_CODE_ENABLE_TELEMETRY = "0";
                DISABLE_TELEMETRY = "1";
                DISABLE_ERROR_REPORTING = "1";
                CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS = "1";
              };
            };
            mcpServers.bifrost = {
              type = "http";
              url = topology.bifrost.mcpUrl;
            };
          };
        };
      };
    }
  ];
}
