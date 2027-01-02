{
  lib,
  self,
  nativeHosts,
}: let
  host = self.nixosConfigurations.rwslaptop;
  inherit (host) config;
  package = host.pkgs.displaylink.override {
    linuxPackages = config.boot.kernelPackages;
  };
in
  lib.optionalAttrs (nativeHosts self.nixosConfigurations != {}) {
    # This test tests the DisplayLink option of the laptop to ensure the other tests in this file look
    # at a host that uses DisplayLink.
    testLaptopEnablesDisplayLink = {
      expr = config.myConfig.displaylink.enable;
      expected = true;
    };
    # This test tests the extra kernel modules of the laptop to ensure the evdi module matches the
    # kernel that the laptop starts.
    testEvdiModuleIsBuiltForSelectedKernel = {
      expr = builtins.elem config.boot.kernelPackages.evdi.outPath (map (p: p.outPath) config.boot.extraModulePackages);
      expected = true;
    };
    # This test tests the kernel modules that the laptop loads at boot to ensure DisplayLink finds its
    # virtual screens without a manual step.
    testEvdiModuleIsLoadedAtBoot = {
      expr = builtins.elem "evdi" config.boot.kernelModules;
      expected = true;
    };
    # This test tests the start command of the DisplayLink service to ensure the program and the
    # kernel module have matching versions.
    testDisplayLinkServiceUsesPackageForSelectedKernel = {
      expr = config.systemd.services.dlm.serviceConfig.ExecStart;
      expected = "${package}/bin/DisplayLinkManager";
    };
    # This test tests the system packages of the laptop to ensure the installed package is the one
    # that the service uses.
    testDisplayLinkPackageForSelectedKernelIsInstalled = {
      expr = builtins.elem package.outPath (map (p: p.outPath) config.environment.systemPackages);
      expected = true;
    };
  }
