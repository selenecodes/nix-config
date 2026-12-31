{
  lib,
  self,
  nativeHosts,
}: let
  inherit (self.nixosConfigurations.gayming) config;
  laptop = self.nixosConfigurations.rwslaptop.config;
in
  lib.optionalAttrs (nativeHosts self.nixosConfigurations != {}) {
    testNothingIsOpenToEveryNetwork = {
      expr = lib.getAttrs ["allowedTCPPorts" "allowedTCPPortRanges" "allowedUDPPorts" "allowedUDPPortRanges"] config.networking.firewall;
      expected = {
        allowedTCPPorts = [];
        allowedTCPPortRanges = [];
        allowedUDPPorts = [];
        allowedUDPPortRanges = [];
      };
    };
    testLaptopAcceptsNoConnections = {
      expr = {
        ssh = laptop.services.openssh.enable;
        inherit (laptop.networking.firewall) allowedTCPPorts allowedUDPPorts;
      };
      expected = {
        ssh = false;
        allowedTCPPorts = [];
        allowedUDPPorts = [];
      };
    };
  }
