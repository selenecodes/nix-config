{forHosts}:
forHosts "all" ({
  config,
  home,
  darwin,
  ...
}: {
  # This test tests container isolation to ensure Darwin starts its VM and Linux preserves the
  # Docker CLI.
  testRootlessPodmanCoexistsWithDocker = {
    expr =
      home.services.podman.enable
      && (
        if darwin
        then home.services.podman.machines.podman-machine-default.autoStart
        else config.virtualisation.podman.enable && !config.virtualisation.podman.dockerCompat
      );
    expected = true;
  };
})
