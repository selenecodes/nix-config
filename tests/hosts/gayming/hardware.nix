{forHosts}:
forHosts ["gayming"] ({config, ...}: {
  # This test tests gaming hardware support to ensure CPU updates and 32-bit graphics remain available.
  testDesktopEnablesAmdMicrocodeAndMultilib = {
    expr = config.hardware.cpu.amd.updateMicrocode && config.hardware.graphics.enable32Bit;
    expected = true;
  };
})
