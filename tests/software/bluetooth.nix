{forHosts}:
forHosts "linux" ({config, ...}: {
  # This test tests Bluetooth startup to ensure paired devices can reconnect and be managed.
  testBluetoothPowersOnWithBlueman = {
    expr = config.hardware.bluetooth.powerOnBoot && config.services.blueman.enable;
    expected = true;
  };
})
