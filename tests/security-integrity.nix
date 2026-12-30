{
  lib,
  self,
}: let
  hosts = {inherit (self.nixosConfigurations) gayming rwslaptop;};
  onEveryHost = check: lib.mapAttrs (_: host: check host.config) hosts;
  everyHost = value: lib.mapAttrs (_: _: value) hosts;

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
  # The rules of nix-mineral do not cover these files.
  testKeysAreAudited = {
    expr = onEveryHost (config: let
      inherit (config.security.audit) rules;
      has = lib.flip lib.elem rules;
    in {
      inherit (config.security.audit) enable;
      # An unknown folder must not stop the other rules from loading, and the first match wins.
      first = lib.head rules;
      watched = map (rule: map (arch: has "-a always,exit -F arch=${arch} ${rule}") ["b64" "b32"]) [
        "-F path=/home/selene/.config/sops/age/keys.txt -F perm=rwa -F key=sops-key"
        "-F path=/home/selene/.ssh/authorized_keys -F perm=wa -F key=ssh-access"
        "-F dir=/etc/ssh -F perm=wa -F key=ssh-access"
      ];
      upstream = lib.any (lib.hasSuffix "-k identity") rules;
    });
    expected = everyHost {
      enable = "lock";
      first = "-i";
      watched = lib.replicate 3 [true true];
      upstream = true;
    };
  };
}
