{forHosts}:
forHosts ["rwslaptop"] ({config, ...}: {
  # This test tests root filesystem mapping to ensure boot uses the unlocked LUKS device.
  testLaptopMountsEncryptedRoot = {
    expr = config.fileSystems."/".device;
    expected = "/dev/mapper/cryptroot";
  };
})
