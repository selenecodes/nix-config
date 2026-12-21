let
  topology = import ../../lib/ai/topology.nix;
  # The Codex desktop app ships inside the ChatGPT desktop app. nixpkgs builds
  # it for Linux and macOS and points its bundled runtime at pkgs.codex, so the
  # app and the CLI below run the same Codex version.
  desktopModule = {pkgs, ...}: {environment.systemPackages = [pkgs.chatgpt];};
in {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module = desktopModule;
      };
      darwin = {
        targets = ["*"];
        module = desktopModule;
      };
      homeManager = {
        targets = ["*"];
        module = {
          programs.codex = {
            enable = true;
            # Picks up the shared programs.mcp servers (Bifrost) from config/base.
            enableMcpIntegration = true;
            # Codex writes to config.toml at runtime (e.g. "Trust folder" adds a
            # [projects."<path>"] entry), so a read-only store symlink breaks
            # project creation. Merge the declared settings into a writable file
            # on activation instead; declared values still win.
            mutableSettings = true;
            settings = {
              # Nix pins the version; don't nag about npm/brew upgrades.
              check_for_update_on_startup = false;
              analytics.enabled = false;
              feedback.enabled = false;
              # Bifrost has no OpenAI provider, so the default stays on the
              # ChatGPT sign-in. The Azure models are reachable through the
              # `bifrost` profile below.
              model_providers.bifrost = {
                name = "Bifrost (proxy)";
                base_url = topology.bifrost.baseUrl;
                wire_api = "responses";
              };
            };
            # `codex --profile bifrost`
            profiles.bifrost = {
              model_provider = "bifrost";
              model = "azure/gpt-6.1-sol";
              model_context_window = topology.bifrost.azureContextLimit;
            };
          };
        };
      };
    }
  ];
}
