{forHosts}:
forHosts ["gayming"] ({config, ...}: {
  # This test tests compressed swap to ensure the kernel prefers zram to dropping cached data.
  testGamingSwapUsesZstdAndHighSwappiness = {
    expr = config.zramSwap.enable && config.zramSwap.algorithm == "zstd" && config.boot.kernel.sysctl."vm.swappiness" == 180;
    expected = true;
  };
})
