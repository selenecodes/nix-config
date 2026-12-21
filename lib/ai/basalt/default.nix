{lib}: let
  ai = import ../lib.nix {inherit lib;};
  topology = import ../topology.nix;
  qwen = import ./qwen4-35b-a3b.nix {inherit (ai) mkAiModel;};
  muse = import ./muse-glimmer-1.5.nix {inherit (ai) mkAiModel;};
  # Switch back to Qwen by setting activeModel = qwen.
  activeModel = muse;
in
  ai.mkAiProvider {
    name = "basalt";
    models = [qwen muse];
    local = true;
    inherit activeModel;
    bifrost = {
      proxy_config.type = "environment";
      network_config = {
        base_url = topology.basalt.url;
        allow_private_network = true;
        default_request_timeout_in_seconds = 600;
      };
      custom_provider_config = {
        base_provider_type = "openai";
        is_key_less = true;
        allowed_requests = {
          list_models = true;
          chat_completion = true;
          chat_completion_stream = true;
          responses = true;
          responses_stream = true;
        };
      };
      keys = [
        {
          name = "basalt-local-model";
          value = "";
          models = [activeModel.name];
          weight = 1.0;
        }
      ];
    };
  }
