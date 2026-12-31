{forHosts}:
forHosts "all" ({
  name,
  config,
  darwin,
  hasCask,
  ...
}: {
  # This test tests device management to ensure the laptop stays free of desktop receiver tools.
  testLogitechUsesNativePeripheralTools = {
    expr =
      if darwin
      then hasCask "openlogi"
      else config.hardware.logitech.wireless.enable;
    expected = name != "rwslaptop";
  };
})
