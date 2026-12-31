{forHosts}:
forHosts ["rwslaptop"] ({config, ...}: {
  # This test tests laptop inbound access to ensure mobile networks cannot reach a login service.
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
})
