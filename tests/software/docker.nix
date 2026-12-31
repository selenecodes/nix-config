{forHosts}:
forHosts "linux" ({host, ...}: {
  # This test tests Docker activation to ensure the Compose gateway has a container engine.
  testDockerEnabled = {
    expr = host.config.virtualisation.docker.enable;
    expected = true;
  };
  # This test tests OCI backend selection to ensure services keep using Docker alongside Podman.
  testOciContainersUseDockerBackend = {
    expr = host.config.virtualisation.oci-containers.backend;
    expected = "docker";
  };
})
