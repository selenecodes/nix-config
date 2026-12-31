{
  lib,
  self,
  nativeHosts,
}: let
  inherit (self.nixosConfigurations.gayming) config;
in
  lib.optionalAttrs (nativeHosts self.nixosConfigurations != {}) {
    testNestedVirtualizationIsOff = {
      expr = lib.elem "options kvm_amd nested=0" (lib.splitString "\n" config.boot.extraModprobeConfig);
      expected = true;
    };
    testKernelImageIsProtected = {
      expr = config.security.protectKernelImage;
      expected = true;
    };
  }
