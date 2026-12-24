{
  lib,
  self,
}: let
  gayming = self.nixosConfigurations.gayming;
  hosts = lib.getAttrs ["gayming" "rwslaptop"] self.nixosConfigurations;
  withSettings = host: settings: (host.extendModules {modules = [{myConfig.security = settings;}];}).config;
  failures = config: map (item: item.message) (builtins.filter (item: !item.assertion) config.assertions);
  authorizedKeys = config: config.users.users.selene.openssh.authorizedKeys.keys;

  # Made up. They have the right shape, but belong to no key.
  hardwareKey = name: "sk-ssh-ed25519@openssh.com AAAA${name}";
  credential = name: "${name},${name},es256,+presence";
  hardwareOnly = keys:
    withSettings gayming {
      ssh = {
        hardwareKeys = keys;
        requireHardwareKey = true;
      };
    };
  pam = host: settings: withSettings host {yubikey.pam = settings;};
  # The control and position of the rules that matter for one PAM service.
  authRules = config: service: let
    rules = lib.filterAttrs (_: rule: rule.enable) config.security.pam.services.${service}.rules.auth;
  in {
    key = rules.u2f.control or null;
    beforePassword = rules ? u2f && rules.u2f.order < rules.unix.order;
    password = rules.unix.control;
  };
in {
  testSshAcceptsOnlyDeclaredKeys = {
    expr = {
      inherit (gayming.config.services.openssh) authorizedKeysFiles;
      inherit (gayming.config.services.openssh.settings) AllowUsers KbdInteractiveAuthentication PasswordAuthentication PermitRootLogin;
      keys = map (key: lib.head (lib.splitString " " key)) (authorizedKeys gayming.config);
    };
    expected = {
      authorizedKeysFiles = ["/etc/ssh/authorized_keys.d/%u"];
      AllowUsers = ["selene"];
      KbdInteractiveAuthentication = false;
      PasswordAuthentication = false;
      PermitRootLogin = "no";
      keys = ["ssh-rsa"];
    };
  };
  testHardwareKeysAreAddedToTheExistingKey = {
    expr = let
      config = withSettings gayming {
        ssh = {
          hardwareKeys = [(hardwareKey "one")];
          verifyHardwareKeys = true;
        };
      };
    in {
      added = lib.subtractLists (authorizedKeys gayming.config) (authorizedKeys config);
      keepsExisting = lib.all (key: lib.elem key (authorizedKeys config)) (authorizedKeys gayming.config);
      algorithms = config.services.openssh.settings.PubkeyAcceptedAlgorithms;
      failures = failures config;
    };
    expected = {
      added = ["verify-required ${hardwareKey "one"}"];
      keepsExisting = true;
      algorithms = null;
      failures = [];
    };
  };
  testRequiringHardwareKeysNeedsTwoDifferentKeys = {
    expr = map (keys: lib.length (failures (hardwareOnly keys))) [
      []
      [(hardwareKey "one")]
      [(hardwareKey "one") "${hardwareKey "one"} same key"]
      [(hardwareKey "one") (hardwareKey "two")]
    ];
    expected = [1 1 1 0];
  };
  testRequiringHardwareKeysRefusesOtherTypes = {
    expr = (hardwareOnly [(hardwareKey "one") (hardwareKey "two")]).services.openssh.settings.PubkeyAcceptedAlgorithms;
    expected = "sk-ssh-ed25519@openssh.com";
  };
  testPamDoesNotUseKeysByDefault = {
    expr =
      lib.mapAttrs (_: host: {
        services = builtins.attrNames (lib.filterAttrs (_: service: service.u2f.enable) host.config.security.pam.services);
        file = host.config.environment.etc ? u2f-mappings;
      })
      hosts;
    expected =
      lib.mapAttrs (_: _: {
        services = [];
        file = false;
      })
      hosts;
  };
  testPamKeepsThePasswordAsFallback = {
    expr =
      lib.mapAttrs (_: host: let
        config = pam host {
          services = ["sudo" "polkit" "login"];
          credentials = [(credential "one")];
        };
      in {
        rules = lib.genAttrs ["sudo" "polkit-1" "login" "su"] (authRules config);
        mappings = config.environment.etc.u2f-mappings.text;
        failures = failures config;
      })
      hosts;
    expected =
      lib.mapAttrs (_: _: {
        rules =
          lib.genAttrs ["sudo" "polkit-1" "login"] (_: {
            key = "sufficient";
            beforePassword = true;
            password = "sufficient";
          })
          // {
            su = {
              key = null;
              beforePassword = false;
              password = "sufficient";
            };
          };
        mappings = "selene:${credential "one"}\n";
        failures = [];
      })
      hosts;
  };
  testPamNeedsEnrolledKeys = {
    expr = map (settings: lib.length (failures (pam gayming ({services = ["sudo"];} // settings)))) [
      {}
      {
        control = "required";
        credentials = [(credential "one")];
      }
      {
        control = "required";
        credentials = [(credential "one") (credential "one")];
      }
      {
        control = "required";
        credentials = [(credential "one") (credential "two")];
      }
    ];
    expected = [1 1 1 0];
  };
  testPamRefusesKeysThatNeedNoTouch = {
    expr = (pam gayming {credentials = ["one,one,es256,"];}).myConfig.security.yubikey.pam.credentials;
    expectedError.type = "ThrownError";
  };
}
