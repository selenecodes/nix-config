{
  lib,
  rwslaptop,
}: let
  inherit (rwslaptop) config;
  package = rwslaptop.pkgs.displaylink.override {
    linuxPackages = config.boot.kernelPackages;
  };
in {
  testEnabled = {
    expr = config.myConfig.displaylink.enable;
    expected = true;
  };
  testEvdiPackageUsesSelectedKernel = {
    expr = builtins.elem config.boot.kernelPackages.evdi.outPath (map (p: p.outPath) config.boot.extraModulePackages);
    expected = true;
  };
  testEvdiModuleLoaded = {
    expr = builtins.elem "evdi" config.boot.kernelModules;
    expected = true;
  };
  testServiceUsesSelectedPackage = {
    expr = config.systemd.services.dlm.serviceConfig.ExecStart;
    expected = "${package}/bin/DisplayLinkManager";
  };
  testMatchingPackageInstalled = {
    expr = builtins.elem package.outPath (map (p: p.outPath) config.environment.systemPackages);
    expected = true;
  };
  # The driver is tied to the kernel, so switching it off must remove it completely.
  testCanBeDisabled = {
    expr = let
      disabled = (rwslaptop.extendModules {modules = [{myConfig.displaylink.enable = lib.mkForce false;}];}).config;
    in {
      driver = builtins.elem "displaylink" disabled.services.xserver.videoDrivers;
      service = disabled.systemd.services ? dlm;
    };
    expected = {
      driver = false;
      service = false;
    };
  };
}
