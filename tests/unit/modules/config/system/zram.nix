{
  lib,
  nixosHosts,
}:
lib.mapAttrs (_: host: {
  testEnabledByDefault = {
    expr = {
      default = host.options.myConfig.zram.enable.default;
      inherit (host.config.zramSwap) enable algorithm memoryPercent;
    };
    expected = {
      default = true;
      enable = true;
      algorithm = "zstd";
      memoryPercent = 50;
    };
  };
  testCanBeDisabled = {
    expr = (host.extendModules {modules = [{myConfig.zram.enable = false;}];}).config.zramSwap.enable;
    expected = false;
  };
})
nixosHosts
