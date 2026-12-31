{forHosts}:
forHosts ["gayming"] ({config, ...}: {
  # This test tests desktop filesystem types to ensure the EFI partition remains firmware readable.
  testDesktopMountsExt4RootAndFatEfi = {
    expr = map (mount: config.fileSystems.${mount}.fsType) ["/" "/boot"];
    expected = ["ext4" "vfat"];
  };
})
