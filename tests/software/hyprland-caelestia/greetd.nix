{forHosts}:
forHosts "linux" ({config, ...}: {
  # This test tests greeter service type to ensure queued network jobs cannot delay login.
  testGreeterStartsWithoutWaitingForIdle = {
    expr = config.systemd.services.greetd.serviceConfig.Type;
    expected = "simple";
  };
})
