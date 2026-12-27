_: {
  repository.features = [
    {
      nixos = {
        # The laptop has no SSH server.
        targets = ["gayming"];
        module = {
          config,
          lib,
          ...
        }: {
          options.myConfig.security.crowdsec.enable = lib.mkEnableOption "CrowdSec SSH alerts in simulation mode";

          config = lib.mkIf config.myConfig.security.crowdsec.enable {
            services.crowdsec = {
              enable = true;
              # The nixpkgs setup service still contacts the Hub at startup.
              autoUpdateService = false;
              extraGroups = ["systemd-journal"];
              hub.collections = ["crowdsecurity/sshd"];
              settings = {
                acquisitions = [
                  {
                    source = "journalctl";
                    journalctl_filter = ["_SYSTEMD_UNIT=sshd.service"];
                    labels.type = "syslog";
                  }
                ];
                simulation.simulation = true;
                config.api.server = {
                  listen_uri = "127.0.0.1:18080";
                  online_client.credentials_path = null;
                };
              };
            };

            # Keep local credentials, the Hub cache and alert history across boots.
            users.users.crowdsec = {
              home = "/var/lib/crowdsec";
              createHome = true;
              homeMode = "0700";
            };
          };
        };
      };
    }
  ];
}
