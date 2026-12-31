{forHosts}:
forHosts "linux" ({config, ...}: {
  # This test tests keyboard support to ensure logged-in users can configure Wooting devices.
  testLinuxEnablesWootingDeviceAccess = {
    expr = config.hardware.wooting.enable;
    expected = true;
  };
})
