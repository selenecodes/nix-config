{forHosts}:
forHosts "all" ({
  config,
  darwin,
  ...
}: {
  # This test tests DNS precedence to ensure both address families have fallback resolvers.
  testHostsUseDualStackCloudflareResolvers = {
    expr =
      if darwin
      then config.networking.dns
      else config.networking.nameservers;
    expected = ["1.1.1.1" "1.0.0.1" "2606:4700:4700::1111" "2606:4700:4700::1001"];
  };
})
