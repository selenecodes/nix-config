{
  self,
  lib,
}: let
  hosts = lib.getAttrs ["gayming" "rwslaptop"] self.nixosConfigurations;
  enabled =
    (hosts.gayming.extendModules {
      modules = [
        {
          myConfig.security = {
            fapolicyd.enable = true;
            crowdsec.enable = true;
            vulnix.enable = true;
            sbomnix.enable = true;
          };
        }
      ];
    }).config;
  inherit (enabled.services.crowdsec) settings;
in {
  testMonitoringIsOptIn = {
    expr = lib.all (host: let
      inherit (host.config) services systemd;
    in
      !services.crowdsec.enable
      && !(systemd.services ? fapolicyd)
      && !(systemd.user.timers ? vulnix)
      && !(systemd.user.timers ? sbomnix)) (lib.attrValues hosts);
    expected = true;
  };
  testCrowdSecStaysLocal = {
    expr = {
      inherit (settings.config.api.server) listen_uri;
      inherit (settings.config.api.server.online_client) credentials_path;
      inherit (settings.simulation) simulation;
      inherit (enabled.services.crowdsec) enable autoUpdateService;
      inherit (enabled.services.crowdsec.hub) collections;
    };
    expected = {
      enable = true;
      autoUpdateService = false;
      collections = ["crowdsecurity/sshd"];
      listen_uri = "127.0.0.1:18080";
      credentials_path = null;
      simulation = true;
    };
  };
  testFapolicydOnlyReports = {
    expr = let
      inherit (enabled.environment) etc;
    in
      lib.hasInfix "permissive = 1" etc."fapolicyd/fapolicyd.conf".text
      && etc."fapolicyd/compiled.rules".mode == "0444"
      && lib.hasSuffix "/bin/fapolicyd" enabled.systemd.services.fapolicyd.serviceConfig.ExecStart;
    expected = true;
  };
  testReportsUsePrimaryUser = {
    expr = lib.all (name: let
      inherit (enabled.systemd.user) timers services;
    in
      timers.${name}.timerConfig.Persistent
      && timers.${name}.unitConfig.ConditionUser == enabled.myConfig.user.name
      && services.${name}.unitConfig.ConditionUser == enabled.myConfig.user.name
      && services.${name}.serviceConfig.NoNewPrivileges) ["vulnix" "sbomnix"];
    expected = true;
  };
}
