{
  lib,
  self,
}: let
  hosts = lib.getAttrs ["gayming" "rwslaptop"] self.nixosConfigurations;
  inherit (hosts) gayming;
  # The hash of no real device.
  rules = ''allow hash "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="'';
  configure = usbguard: (gayming.extendModules {modules = [{myConfig.security = {inherit usbguard;};}];}).config;
  failures = usbguard:
    map (a: a.message) (builtins.filter (a: !a.assertion && lib.hasInfix "usbguard" a.message) (configure usbguard).assertions);
  enabled = configure {
    enable = true;
    inherit rules;
  };
  withFile = configure {
    enable = true;
    rulesFile = "/run/secrets/usbguard-rules";
  };
in {
  testUsbguardIsOffByDefault = {
    expr = lib.mapAttrs (_: host: host.config.services.usbguard.enable) hosts;
    expected = {
      gayming = false;
      rwslaptop = false;
    };
  };
  testUsbguardNeedsRules = {
    expr = map (rules:
      lib.length (failures {
        enable = true;
        inherit rules;
      })) ["" "# allow nothing yet\n"];
    expected = [1 1];
  };
  testUsbguardRefusesSerialNumbersInTheRepository = {
    expr = map (rule:
      lib.length (failures {
        enable = true;
        rules = "# No serial number\n${rule}";
      })) [''allow serial "123"'' ''allow serial   "123"'' ''allow serial one-of { "123" "456" }'' ''allow serial "" name "Key"'' rules];
    expected = [1 1 1 0 0];
  };
  testUsbguardAcceptsOneSourceOfRules = {
    expr = {
      file = failures {
        enable = true;
        rulesFile = "/run/secrets/usbguard-rules";
      };
      both = lib.length (failures {
        enable = true;
        rulesFile = "/run/secrets/usbguard-rules";
        inherit rules;
      });
    };
    expected = {
      file = [];
      both = 1;
    };
  };
  testUsbguardKeepsBootDevicesAndBlocksNewOnes = {
    expr = lib.getAttrs ["IPCAllowedUsers" "implicitPolicyTarget" "insertedDevicePolicy" "presentControllerPolicy" "presentDevicePolicy"] enabled.services.usbguard;
    expected = {
      IPCAllowedUsers = ["root"];
      implicitPolicyTarget = "block";
      insertedDevicePolicy = "apply-policy";
      presentControllerPolicy = "keep";
      presentDevicePolicy = "keep";
    };
  };
  testUsbguardReadsTheSecretFile = {
    expr = withFile.services.usbguard.ruleFile;
    expected = "/run/secrets/usbguard-rules";
  };
  # It approves new devices without asking when the laptop has memory protection.
  testThunderboltApprovalIsOptIn = {
    expr = lib.mapAttrs (_: host: host.config.services.hardware.bolt.enable) hosts;
    expected = {
      gayming = false;
      rwslaptop = false;
    };
  };
  testFirmwareUpdatesAreListedOnBothHosts = {
    expr = lib.mapAttrs (_: host: host.config.services.fwupd.enable) hosts;
    expected = {
      gayming = true;
      rwslaptop = true;
    };
  };
}
