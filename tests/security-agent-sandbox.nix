{
  lib,
  self,
}: let
  topology = import ../lib/ai/topology.nix;
  inherit (self.nixosConfigurations) gayming;
  enabled = (gayming.extendModules {modules = [{myConfig.agentSandbox.enable = true;}];}).config;
  inherit (enabled.myConfig) agentSandbox;
  unit = enabled.systemd.user.services.openshell-gateway;
  endpoints = lib.concatMap (rule: rule.endpoints) (lib.attrValues agentSandbox.policy.network_policies) ++ agentSandbox.claudeProfile.endpoints;
in {
  testAgentSandboxIsOffByDefault = {
    expr = {
      gayming = gayming.config.myConfig.agentSandbox.enable;
      rwslaptop = self.nixosConfigurations.rwslaptop.config.myConfig.agentSandbox.enable;
      service = gayming.config.systemd.user.services ? openshell-gateway;
    };
    expected = {
      gayming = false;
      rwslaptop = false;
      service = false;
    };
  };
  testAgentSandboxAssertionsPass = {
    expr = map (check: check.message) (builtins.filter (check: !check.assertion) enabled.assertions);
    expected = [];
  };
  testAgentSandboxGatewayUsesVmsOnLoopback = {
    expr = {
      inherit (agentSandbox.gateway.openshell.gateway) bind_address compute_driver;
      drivers = builtins.attrNames agentSandbox.gateway.openshell.drivers;
      inherit (agentSandbox.gateway.openshell.drivers.vm) enable_bind_mounts;
      pinned = map (lib.hasInfix "@sha256:") (with agentSandbox.gateway.openshell.drivers.vm; [bootstrap_image default_image]);
      startsAtLogin = unit.wantedBy;
    };
    expected = {
      bind_address = "127.0.0.1:17670";
      compute_driver = "vm";
      drivers = ["vm"];
      enable_bind_mounts = false;
      pinned = [true true];
      startsAtLogin = [];
    };
  };
  # OpenShell only logs violations unless every endpoint says "enforce".
  testAgentSandboxPolicyIsEnforced = {
    expr = lib.unique (map (endpoint: endpoint.enforcement) endpoints);
    expected = ["enforce"];
  };
  testAgentSandboxOnlyReachesTheModelApi = {
    expr = {
      hosts = lib.unique (map (endpoint: "http://${endpoint.host}:${toString endpoint.port}") endpoints);
      paths = lib.sort lib.lessThan (lib.unique (map (endpoint: endpoint.path) endpoints));
    };
    expected = {
      hosts = [(builtins.replaceStrings ["127.0.0.1"] ["host.openshell.internal"] topology.bifrost.url)];
      paths = ["/anthropic/v1/**" "/v1/**"];
    };
  };
  testAgentSandboxGatewayCannotSeeHomeOrSecrets = {
    expr = {
      inherit (unit.serviceConfig) ProtectHome ProtectSystem NoNewPrivileges;
      telemetry = unit.environment.OPENSHELL_TELEMETRY_ENABLED;
      visible = builtins.filter (path: !(lib.elem "-${path}" unit.serviceConfig.InaccessiblePaths)) ["/run/secrets" "/run/docker.sock" "/run/podman" "/run/dbus"];
    };
    expected = {
      ProtectHome = "tmpfs";
      ProtectSystem = "strict";
      NoNewPrivileges = true;
      telemetry = "false";
      visible = [];
    };
  };
}
