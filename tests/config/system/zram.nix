{forHosts}:
forHosts "linux" ({
  host,
  config,
  ...
}: {
  # This test tests compressed swap defaults to ensure the device is bounded and never writes to disk.
  testZramDefaultsToHalfRamWithZstd = {
    expr = {inherit (config.zramSwap) enable algorithm memoryPercent priority writebackDevice;};
    expected = {
      enable = true;
      algorithm = "zstd";
      memoryPercent = 50;
      priority = 5;
      writebackDevice = null;
    };
  };
  # This test tests the explicit opt-out to ensure hosts can disable compressed swap.
  testExplicitZramOptOutDisablesSwapDevice = {
    expr = (host.extendModules {modules = [{myConfig.zram.enable = false;}];}).config.zramSwap.enable;
    expected = false;
  };
})
