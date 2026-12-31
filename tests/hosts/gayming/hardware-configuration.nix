{forHosts}:
forHosts ["gayming"] ({config, ...}: {
  # This test tests desktop filesystem types to ensure the EFI partition remains firmware readable.
  testDesktopMountsTemporaryRootAndFatEfi = {
    expr = map (mount: config.fileSystems.${mount}.fsType) ["/" "/boot"];
    expected = ["tmpfs" "vfat"];
  };
})
