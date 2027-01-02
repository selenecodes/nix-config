{
  lib,
  self,
  nativeHosts,
}: let
  inherit (self.nixosConfigurations.gayming) config;
  laptop = self.nixosConfigurations.rwslaptop.config;
in
  lib.optionalAttrs (nativeHosts self.nixosConfigurations != {}) {
    # This test tests the firewall ports of gayming that are open on every interface to ensure a
    # module cannot expose a service to unknown networks by opening a port globally.
    testGaymingOpensNoPortToEveryNetwork = {
      expr = lib.getAttrs ["allowedTCPPorts" "allowedTCPPortRanges" "allowedUDPPorts" "allowedUDPPortRanges"] config.networking.firewall;
      expected = {
        allowedTCPPorts = [];
        allowedTCPPortRanges = [];
        allowedUDPPorts = [];
        allowedUDPPortRanges = [];
      };
    };
    # This test tests the SSH server and the open ports of the laptop to ensure the laptop offers no
    # service on networks outside the home.
    testLaptopRunsNoSshServerAndOpensNoPorts = {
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
