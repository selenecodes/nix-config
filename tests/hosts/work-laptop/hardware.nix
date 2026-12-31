{forHosts}:
forHosts ["rwslaptop"] ({config, ...}: {
  # This test tests laptop GPU selection to ensure driver updates follow the selected kernel.
  testLaptopUsesStableOpenNvidiaDriver = {
    expr = config.hardware.nvidia.open && config.hardware.nvidia.package.outPath == config.boot.kernelPackages.nvidiaPackages.stable.outPath;
    expected = true;
  };
})
