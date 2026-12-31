{forHosts}:
forHosts "all" ({home, ...}: {
  # This test tests codex activation to ensure the desktop runtime has its companion CLI.
  testHomeManagerEnablesCodex = {
    expr = home.programs.codex.enable;
    expected = true;
  };
  # This test tests writable settings to ensure trusting a project can update config.toml.
  testCodexAllowsRuntimeProjectTrustChanges = {
    expr = home.programs.codex.mutableSettings;
    expected = true;
  };
  # This test tests proxy selection to ensure Azure routing requires the Bifrost profile.
  testCodexKeepsGatewayOptInAndAnalyticsOff = {
    expr = let
      inherit (home.programs.codex) settings profiles;
    in {
      defaultProvider = settings.model_provider or null;
      provider = profiles.bifrost.model_provider;
      endpoint = settings.model_providers.bifrost.base_url;
      telemetry = settings.analytics.enabled || settings.feedback.enabled;
    };
    expected = {
      defaultProvider = null;
      provider = "bifrost";
      endpoint = "http://127.0.0.1:4000/v1";
      telemetry = false;
    };
  };
})
