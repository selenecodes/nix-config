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
              # Disable the "while you were away" session recaps.
              awaySummaryEnabled = false;
              # No Co-Authored-By trailers, PR footers or session links.
              attribution = {
                commit = "";
                pr = "";
                sessionUrl = false;
              };
              # Extra /model rows after the built-in aliases. Gateway discovery can't
              # list these: it needs a non-OAuth credential and keeps only claude/
              # anthropic IDs. No `behavesAs`: it would send Claude thinking/effort
              # params to Azure.
              modelPicker.options = [
                {
                  model = "azure/gpt-6.2-sol";
                  label = "GPT-6.2 Sol (Azure)";
                }
                {
                  model = "azure/gpt-6.2-astra";
                  label = "GPT-6.2 Astra (Azure)";
                }
                {
                  model = "azure/gpt-6.1-terra";
                  label = "GPT-6.1 Terra (Azure)";
                }
                {
                  model = "azure/gpt-6-luna";
                  label = "GPT-6 Luna (Azure)";
                }
              ];
              env = {
                # All traffic goes through Bifrost. Sign in with `/login`: Bifrost
                # forwards the subscription OAuth token (sk-ant-oat…) to Anthropic
                # for Claude models. Do NOT set ANTHROPIC_AUTH_TOKEN/ANTHROPIC_API_KEY
                # here; either would replace the subscription login.
                # Aliases (opus/sonnet/haiku/fable) stay on Anthropic; Azure models
                # are extra rows in /model (see modelPicker above).
                ANTHROPIC_BASE_URL = "${topology.bifrost.url}/anthropic";
                # Only applies to model IDs Claude Code doesn't recognize (the Azure
                # rows), which it would otherwise treat as 1M. Bifrost reports 922K.
                CLAUDE_CODE_MAX_CONTEXT_TOKENS = toString topology.bifrost.azureContextLimit;
                DISABLE_ERROR_REPORTING = "1";
                CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS = "1";
              };
            };
            # Picks up the shared programs.mcp servers (Bifrost) from config/base.
            enableMcpIntegration = true;
          };
        };
      };
    }
  ];
}
