{
  lib,
  self,
}: let
  host = self.nixosConfigurations.gayming;
  withVm = settings:
    (host.extendModules {
      modules = [{myConfig.security.isolatedVm = {enable = true;} // settings;}];
    }).config;
  settings = {
    projectDirectory = "/home/selene/untrusted";
    authorizedKeys = ["ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDd/Kso7GM9OdTROQ1+WMbK3CtNhCpw3W8nlkimnIIFj test"];
  };
  enabled = withVm settings;
  guest = enabled.microvm.vms.dev-vm.config.config;
  rules = enabled.networking.nftables.tables.isolated-vm.content;
  failedAssertions = settings:
    map (assertion: lib.head (lib.splitString " " assertion.message))
    (builtins.filter (assertion: !assertion.assertion) (withVm settings).assertions);
  rejectsFolder = projectDirectory: failedAssertions (settings // {inherit projectDirectory;}) == ["myConfig.security.isolatedVm.projectDirectory"];
in {
  testIsolatedVmIsOffByDefault = {
    expr = {
      inherit (host.config.myConfig.security.isolatedVm) enable;
      module = host.config.microvm.host.enable;
      vms = builtins.attrNames host.config.microvm.vms;
      table = host.config.networking.nftables.tables ? isolated-vm;
    };
    expected = {
      enable = false;
      module = false;
      vms = [];
      table = false;
    };
  };
  testIsolatedVmAcceptsValidSettings = {
    expr = failedAssertions settings;
    expected = [];
  };
  testIsolatedVmNeedsAFolderAndAKey = {
    expr = failedAssertions {};
    expected = ["myConfig.security.isolatedVm.projectDirectory" "myConfig.security.isolatedVm.authorizedKeys"];
  };
  testIsolatedVmRejectsUnsafeFolders = {
    expr = builtins.filter (folder: !(rejectsFolder folder)) [
      "/"
      "/etc"
      "/home"
      "/home/selene"
      "/home/selene/"
      "/home/selene/.ssh"
      "/home/selene/code/../.ssh"
      "/home/selene2/code"
    ];
    expected = [];
  };
  testIsolatedVmSharesOnlyTheStoreAndTheProject = {
    expr = map (share: {inherit (share) source readOnly;}) guest.microvm.shares;
    expected = [
      {
        source = "/nix/store";
        readOnly = true;
      }
      {
        source = "/home/selene/untrusted";
        readOnly = false;
      }
    ];
  };
  testIsolatedVmGetsNoCredentialsOrDevices = {
    expr = {inherit (guest.microvm) credentialFiles devices;};
    expected = {
      credentialFiles = {};
      devices = [];
    };
  };
  testIsolatedVmRootIsInMemory = {
    expr = guest.fileSystems."/".fsType;
    expected = "tmpfs";
  };
  testIsolatedVmCannotReachPrivateNetworks = {
    expr = builtins.filter (rule: !(lib.hasInfix rule rules)) [
      "10.0.0.0/8"
      "100.64.0.0/10"
      "172.16.0.0/12"
      "192.168.0.0/16"
      ''oifname "tailscale0" drop''
      "meta nfproto ipv6 drop"
    ];
    expected = [];
  };
  testIsolatedVmOpensNoHostPorts = {
    expr = enabled.networking.firewall.interfaces ? dev-vm;
    expected = false;
  };
  testNetworkManagerIgnoresTheVmInterface = {
    expr = lib.elem "interface-name:dev-vm" enabled.networking.networkmanager.unmanaged;
    expected = true;
  };
  testIsolatedVmHardening = {
    expr = {
      inherit (guest.security) lockKernelModules;
      sudo = guest.security.sudo.enable;
      agentForwarding = guest.services.openssh.settings.AllowAgentForwarding;
      ptrace = guest.boot.kernel.sysctl."kernel.yama.ptrace_scope";
      wheel = guest.users.groups.wheel.members;
    };
    expected = {
      lockKernelModules = true;
      sudo = false;
      agentForwarding = false;
      ptrace = 1;
      wheel = [];
    };
  };
  # Without this, locking the modules can leave the virtual machine without a network.
  testIsolatedVmLoadsItsNetworkDriver = {
    expr = lib.elem "virtio_net" guest.boot.kernelModules;
    expected = true;
  };
}
