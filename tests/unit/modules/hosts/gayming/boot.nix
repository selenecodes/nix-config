{
  lib,
  self,
  nativeHosts,
}: let
  inherit (self.nixosConfigurations.gayming) config;
in
  lib.optionalAttrs (nativeHosts self.nixosConfigurations != {}) {
    # This test tests the options for the AMD virtualization module to ensure virtual machines cannot
    # use this extra and unneeded part of the kernel.
    testNestedVirtualizationIsDisabled = {
      expr = lib.elem "options kvm_amd nested=0" (lib.splitString "\n" config.boot.extraModprobeConfig);
      expected = true;
    };
    # This test tests the kernel image protection of gayming to ensure the running kernel cannot be
    # replaced, which also turns hibernation off.
    testRunningKernelImageIsProtected = {
      expr = config.security.protectKernelImage;
      expected = true;
    };
  }
