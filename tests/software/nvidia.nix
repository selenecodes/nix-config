{forHosts}:
forHosts "linux" ({config, ...}: {
  # This test tests early GPU support to ensure Wayland has a modesetting device at startup.
  testNvidiaModesettingStartsInInitrd = {
    expr = config.hardware.nvidia.modesetting.enable && builtins.elem "nvidia_drm" config.boot.initrd.kernelModules;
    expected = true;
  };
})
