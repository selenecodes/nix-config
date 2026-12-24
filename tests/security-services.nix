{
  lib,
  self,
}: let
  gayming = self.nixosConfigurations.gayming;
  inherit (gayming) config;
  serviceConfig = name: config.systemd.services.${name}.serviceConfig;
  container = config.virtualisation.oci-containers.containers.basalt;
  # Settings that no sandboxed service may lose.
  strict = {
    LockPersonality = true;
    NoNewPrivileges = true;
    PrivateDevices = true;
    PrivateTmp = true;
    ProtectControlGroups = true;
    ProtectHome = true;
    ProtectKernelModules = true;
    ProtectSystem = "strict";
    RestrictNamespaces = true;
    SystemCallArchitectures = "native";
    UMask = "0077";
  };
in {
  testSandboxedServices = {
    expr = lib.genAttrs config.myConfig.security.services.sandboxed (name: lib.intersectAttrs strict (serviceConfig name));
    expected = lib.genAttrs ["basalt" "basalt-prepare" "docker-basalt" "wake-on-lan"] (_: strict);
  };
  testOnlyWakeOnLanKeepsAPrivilege = {
    expr = map (name: (serviceConfig name).CapabilityBoundingSet) ["basalt" "basalt-prepare" "docker-basalt" "wake-on-lan"];
    expected = ["" "" "" "CAP_NET_ADMIN"];
  };
  testServiceSettingsReplaceTheProfile = {
    expr = let
      changed = gayming.extendModules {modules = [{systemd.services.basalt.serviceConfig.PrivateDevices = false;}];};
    in
      changed.config.systemd.services.basalt.serviceConfig.PrivateDevices;
    expected = false;
  };
  testProxyOnlyConnectsToThisHost = {
    expr = lib.getAttrs ["DynamicUser" "IPAddressAllow" "IPAddressDeny"] (serviceConfig "basalt");
    expected = {
      DynamicUser = true;
      IPAddressAllow = "localhost";
      IPAddressDeny = "any";
    };
  };
  testWakeOnLanCanChangeTheHostsNetworkCards = {
    expr = lib.getAttrs ["AmbientCapabilities" "PrivateUsers"] (serviceConfig "wake-on-lan");
    expected = {
      AmbientCapabilities = "CAP_NET_ADMIN";
      PrivateUsers = false;
    };
  };
  testBasaltContainerIsRestricted = {
    expr = {
      inherit (container) capabilities networks;
      missing = lib.subtractLists container.extraOptions ["--read-only" "--security-opt=no-new-privileges" "--dns=127.0.0.1"];
    };
    expected = {
      capabilities.ALL = false;
      networks = ["basalt"];
      missing = [];
    };
  };
  # The rule matches the interface by name, so both places must agree.
  testBasaltNetworkIsOffline = {
    expr = {
      rule = lib.hasInfix ''iifname "basalt0" drop'' config.networking.nftables.tables.basalt-offline.content;
      network = lib.hasInfix "bridge.name=basalt0 basalt" config.systemd.services.docker-basalt.preStart;
    };
    expected = {
      rule = true;
      network = true;
    };
  };
}
