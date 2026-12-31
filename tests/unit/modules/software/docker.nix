{
  lib,
  nixosHosts,
}:
lib.mapAttrs (_: host: {
  testDockerEnabled = {
    expr = host.config.virtualisation.docker.enable;
    expected = true;
  };
  # Podman is installed too. Basalt and Bifrost must keep running in Docker.
  testDockerStaysTheContainerBackend = {
    expr = {
      inherit (host.config.virtualisation.oci-containers) backend;
      podmanReplacesDocker = host.config.virtualisation.podman.dockerCompat;
    };
    expected = {
      backend = "docker";
      podmanReplacesDocker = false;
    };
  };
})
nixosHosts
