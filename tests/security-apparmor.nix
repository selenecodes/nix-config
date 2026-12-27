{
  lib,
  self,
}: let
  hosts = lib.getAttrs ["gayming" "rwslaptop"] self.nixosConfigurations;
  inherit (hosts) gayming;
  configure = settings: (gayming.extendModules {modules = [{myConfig.security.apparmor = settings;}];}).config;
  enforced = (configure {enforce = ["slack"];}).security.apparmor.policies;
  desktop = lib.getAttrs ["obsidian" "signal" "slack"];
  states = lib.mapAttrs (_: policy: policy.state);
in {
  testDesktopAndCollectionStartInComplainMode = {
    expr = lib.mapAttrs (_: host: states host.config.security.apparmor.policies) hosts;
    expected = lib.genAttrs ["gayming" "rwslaptop"] (_: {
      findmnt = "complain";
      lsblk = "complain";
      top = "complain";
      obsidian = "complain";
      signal = "complain";
      slack = "complain";
    });
  };
  testLoggedDesktopAppsHaveNoDenyRules = {
    # AppArmor also applies deny rules in complain mode.
    expr = lib.any (policy: lib.hasInfix "deny " policy.profile) (lib.attrValues (desktop gayming.config.security.apparmor.policies));
    expected = false;
  };
  testOneAppCanBeEnforced = {
    expr = {
      states = states (desktop enforced);
      deniesSshKeys = lib.mapAttrs (_: policy: lib.hasInfix "audit deny @{HOME}/.ssh/{,**} rwkl," policy.profile) (desktop enforced);
    };
    expected = {
      states = {
        obsidian = "complain";
        signal = "complain";
        slack = "enforce";
      };
      deniesSshKeys = {
        obsidian = false;
        signal = false;
        slack = true;
      };
    };
  };
  testSelectCollectionProfiles = {
    expr = let
      policies =
        (configure {
          profiles = {
            findmnt = "disable";
            top = "enforce";
            acpi = "complain";
          };
        }).security.apparmor.policies;
    in
      !(policies ? findmnt)
      && policies.top.state == "enforce"
      && policies.lsblk.state == "complain"
      && policies.acpi.state == "complain"
      && lib.all (name: lib.hasSuffix "-apparmor-d-selected/${name}" policies.${name}.path) ["top" "lsblk" "acpi"];
    expected = true;
  };
  testOtherSecurityModulesStayActive = {
    # BPF has to be last. See nixos/modules/security/default.nix in nixpkgs.
    expr =
      lib.mapAttrs (_: host: {
        others = lib.subtractLists host.config.security.lsm ["landlock" "yama" "apparmor" "bpf"];
        last = lib.last host.config.security.lsm;
      })
      hosts;
    expected = lib.genAttrs ["gayming" "rwslaptop"] (_: {
      others = [];
      last = "bpf";
    });
  };
  testProfileCoversInstalledObsidian = {
    expr = let
      inherit (gayming.config) home-manager myConfig security;
      installed = builtins.unsafeDiscardStringContext home-manager.users.${myConfig.user.name}.programs.obsidian.package.outPath;
    in
      lib.hasInfix "profile obsidian ${installed}/bin/obsidian " security.apparmor.policies.obsidian.profile;
    expected = true;
  };
  testDisablingProfilesKeepsCisAppArmor = {
    expr = let
      inherit ((configure {enable = false;}).security) apparmor;
    in
      apparmor.enable && apparmor.policies == {};
    expected = true;
  };
}
