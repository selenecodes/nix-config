# Rootless Podman on every host, configured from one place.
#
# Home Manager writes the same ~/.config/containers files on Linux and macOS.
# On macOS it also creates the Podman VM and keeps it running from launchd.
#
# Bifrost runs on it on gayming, as its own user. Docker stays next to it for now:
# Basalt and the other hosts' Bifrost still start their containers through Docker
# (Docker Desktop on studio). The `docker` command keeps pointing at Docker until
# those move to Podman.
_: {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module = {
          config,
          lib,
          ...
        }: {
          # The system half of rootless Podman: the setuid newuidmap/newgidmap
          # wrappers, /etc/containers defaults and the netavark network stack.
          # dockerCompat stays off because it conflicts with virtualisation.docker.
          virtualisation.podman = {
            enable = true;
            autoPrune.enable = true;
          };

          # Rootless containers map their UIDs into these subordinate ranges.
          users.users.${config.myConfig.user.name}.autoSubUidGidRange = true;

          # autoPrune only cleans root's containers. This does the same for every user.
          systemd.user.services.podman-user-prune = {
            description = "Prune this user's Podman resources";
            unitConfig.ConditionUser = "!root";
            serviceConfig = {
              Type = "oneshot";
              ExecStart = "${lib.getExe config.virtualisation.podman.package} system prune --force";
            };
            startAt = "weekly";
          };
        };
      };
      homeManager = {
        targets = ["*"];
        module.services.podman = {
          enable = true;
          # Short names like `postgres` resolve on Docker Hub, as with Docker.
          settings.registries.search = ["docker.io"];
        };
      };
    }
    {
      homeManager = {
        targets = ["studio"];
        # Declare the default machine here instead of the module's built-in one,
        # so its size is set. `podman machine init` only runs when the machine
        # is missing: after changing these values, remove it with
        # `podman machine rm podman-machine-default` and switch again.
        module.services.podman = {
          useDefaultMachine = false;
          machines.podman-machine-default = {
            cpus = 4;
            memory = 8192;
            diskSize = 100;
            # The same host paths the module's default machine shares.
            volumes = [
              "/Users:/Users"
              "/private:/private"
              "/var/folders:/var/folders"
            ];
            autoStart = true;
          };
        };
      };
    }
  ];
}
