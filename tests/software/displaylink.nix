{forHosts}:
forHosts ["rwslaptop"] ({
  host,
  hasPackage,
  ...
}: let
  inherit (host) config;
  package = host.pkgs.displaylink.override {
    linuxPackages = config.boot.kernelPackages;
  };
in {
  # This test tests the DisplayLink default to ensure a fresh host must explicitly opt in.
  testDisplayLinkDefaultsOffAndRejectsStringBooleans = {
    expr = let option = host.options.myConfig.displaylink.enable; in [option.default (option.type.check "true")];
    expected = [false false];
  };
  # This test tests dock opt-out to ensure the manager and driver leave the system profile.
  testDisabledDisplayLinkRemovesManagerAndVideoDriver = {
    expr = let
      disabled = (host.extendModules {modules = [({lib, ...}: {myConfig.displaylink.enable = lib.mkForce false;})];}).config;
    in
      builtins.elem "displaylink" disabled.services.xserver.videoDrivers || hasPackage package disabled.environment.systemPackages;
    expected = false;
  };
  # This test tests laptop dock activation to ensure the external dock is available at boot.
  testLaptopEnablesDisplayLink = {
    expr = config.myConfig.displaylink.enable;
    expected = true;
  };
  # This test tests EVDI kernel selection to ensure the driver ABI matches the booted kernel.
  testEvdiPackageUsesSelectedKernel = {
    expr = builtins.elem config.boot.kernelPackages.evdi.outPath (map (p: p.outPath) config.boot.extraModulePackages);
    expected = true;
  };
  # This test tests EVDI boot loading to ensure the display manager can find the virtual device.
  testEvdiModuleLoaded = {
    expr = builtins.elem "evdi" config.boot.kernelModules;
    expected = true;
  };
  # This test tests the manager executable to ensure systemd cannot start a different driver
  # release.
  testDisplayLinkServiceRunsKernelMatchedManager = {
    expr = config.systemd.services.dlm.serviceConfig.ExecStart;
    expected = "${package}/bin/DisplayLinkManager";
  };
  # This test tests the installed driver package to ensure interactive tools match the running
  # manager.
  testDisplayLinkInstallsKernelMatchedPackage = {
    expr = builtins.elem package.outPath (map (p: p.outPath) config.environment.systemPackages);
    expected = true;
  };
})
