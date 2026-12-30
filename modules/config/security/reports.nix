_: {
  repository.features = [
    {
      nixos = {
        targets = ["gayming" "rwslaptop"];
        module = {
          config,
          lib,
          pkgs,
          ...
        }: let
          cfg = config.myConfig.security;
          tools = {
            vulnix = {
              description = "Check the running system for known vulnerabilities";
              schedule = "Sat 12:00";
              packages = [pkgs.vulnix];
            };
            sbomnix = {
              description = "Inventory the running system in CycloneDX, SPDX and CSV";
              schedule = "Sun 12:00";
              packages = [pkgs.sbomnix pkgs.gnutar pkgs.gzip];
            };
          };
          enabled = lib.filterAttrs (name: _: cfg.${name}.enable) tools;
          # Only the primary user and root can reach the Nix daemon.
          unitConfig.ConditionUser = config.myConfig.user.name;
        in {
          options.myConfig.security =
            lib.mapAttrs (_: tool: {
              enable = lib.mkEnableOption tool.description;
            })
            tools;

          config.systemd.user = {
            timers =
              lib.mapAttrs (_: tool: {
                inherit unitConfig;
                wantedBy = ["timers.target"];
                timerConfig = {
                  OnCalendar = tool.schedule;
                  Persistent = true;
                  RandomizedDelaySec = "30m";
                };
              })
              enabled;
            services =
              lib.mapAttrs (name: tool: {
                inherit unitConfig;
                inherit (tool) description;
                path = [pkgs.coreutils pkgs.jq pkgs.nix] ++ tool.packages;
                serviceConfig = {
                  Type = "oneshot";
                  ExecStart = "${pkgs.bash}/bin/bash ${../../../scripts/closure-report.sh} ${name}";
                  Nice = 15;
                  IOSchedulingClass = "idle";
                  TimeoutStartSec = "2h";
                  NoNewPrivileges = true;
                };
              })
              enabled;
          };
        };
      };
    }
  ];
}
