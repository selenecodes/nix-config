{
  lib,
  self,
}: let
  hosts = {inherit (self.nixosConfigurations) gayming rwslaptop;};
  onEveryHost = check: lib.mapAttrs (_: host: check host.config) hosts;
  everyHost = value: lib.mapAttrs (_: _: value) hosts;

  audited = lib.mapAttrs (_: host: (host.extendModules {modules = [{myConfig.security.audit.enable = true;}];}).config) hosts;
  withoutChecks =
    (self.nixosConfigurations.gayming.extendModules {
      modules = [
        {
          myConfig.security.integrity = {
            files.enable = false;
            storeVerify.enable = false;
          };
        }
      ];
    })
    .config;
in {
  testChecksRunByThemselvesAndReportFailures = {
    expr = onEveryHost (config:
      lib.genAttrs ["file-integrity" "store-verify"] (name: {
        timer = config.systemd.timers.${name}.wantedBy;
        inherit (config.systemd.services.${name}) onFailure wantedBy;
      }));
    expected = everyHost (lib.genAttrs ["file-integrity" "store-verify"] (_: {
      timer = ["timers.target"];
      onFailure = ["integrity-alert@%N.service"];
      # Never as part of startup.
      wantedBy = [];
    }));
  };
  testStoreCheckStaysOutOfTheWay = {
    expr = onEveryHost (config: let
      service = config.systemd.services.store-verify;
    in {
      inherit (service.unitConfig) ConditionACPower;
      inherit (service.serviceConfig) CPUSchedulingPolicy IOSchedulingClass;
    });
    expected = everyHost {
      ConditionACPower = true;
      CPUSchedulingPolicy = "idle";
      IOSchedulingClass = "idle";
    };
  };
  testImportantPlacesAreWatched = {
    expr = onEveryHost (config:
      builtins.filter (rule: !(lib.elem "${rule} Full" (lib.splitString "\n" config.environment.etc."aide.conf".text))) [
        "/etc"
        "/boot"
        "/root"
        "/home/selene/\\\\.ssh"
      ]);
    expected = everyHost [];
  };
  testChecksCanBeTurnedOff = {
    expr = lib.filter (name: withoutChecks.systemd.services ? ${name}) ["file-integrity" "store-verify" "integrity-alert@"];
    expected = [];
  };
  testAuditingIsOffByDefault = {
    expr = onEveryHost (config: config.security.audit.enable || config.security.auditd.enable);
    expected = everyHost false;
  };
  testAuditingNeverStopsTheComputer = {
    expr =
      lib.mapAttrs (_: config: {
        inherit (config.security.audit) enable failureMode;
        daemon = config.security.auditd.enable;
        actions = lib.unique (lib.attrValues (lib.getAttrs ["admin_space_left_action" "disk_error_action" "disk_full_action"] config.security.auditd.settings));
        limits = config.security.audit.rateLimit > 0 && config.security.audit.backlogLimit > 1024;
      })
      audited;
    expected = everyHost {
      enable = true;
      failureMode = "printk";
      daemon = true;
      actions = ["suspend"];
      limits = true;
    };
  };
}
