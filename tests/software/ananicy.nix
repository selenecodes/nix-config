{forHosts}:
forHosts ["gayming"] ({
  config,
  pkgs,
  ...
}: {
  # This test tests process priorities to ensure the scheduler has gaming workload rules.
  testAnanicyUsesCachyRules = {
    expr = config.services.ananicy.enable && config.services.ananicy.rulesProvider.outPath == pkgs.ananicy-rules-cachyos.outPath;
    expected = true;
  };
})
