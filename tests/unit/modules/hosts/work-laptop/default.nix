{rwslaptop}: let
  inherit (rwslaptop) config;
in {
  testLaptopAcceptsNoConnections = {
    expr = {
      ssh = config.services.openssh.enable;
      inherit (config.networking.firewall) allowedTCPPorts allowedUDPPorts;
    };
    expected = {
      ssh = false;
      allowedTCPPorts = [];
      allowedUDPPorts = [];
    };
  };
}
