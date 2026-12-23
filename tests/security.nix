{
  lib,
  self,
}: let
  inherit (self.nixosConfigurations.gayming) config;
  modprobeLines = lib.splitString "\n" config.boot.extraModprobeConfig;
  isBlocked = name: lib.any (lib.hasPrefix "install ${name} ") modprobeLines;
in {
  testUnusedKernelModulesAreBlocked = {
    expr = builtins.filter (name: !(isBlocked name)) ["algif_aead" "dccp" "firewire_core" "rds" "sctp" "tipc"];
    expected = [];
  };
  testBluetoothCryptoModulesStayAvailable = {
    expr = builtins.filter isBlocked ["af_alg" "algif_hash" "algif_skcipher"];
    expected = [];
  };
  testNestedVirtualizationIsOff = {
    expr = lib.elem "options kvm_amd nested=0" modprobeLines;
    expected = true;
  };
  testKernelSysctls = {
    expr = lib.getAttrs ["kernel.kptr_restrict" "kernel.unprivileged_bpf_disabled" "kernel.yama.ptrace_scope"] config.boot.kernel.sysctl;
    expected = {
      "kernel.kptr_restrict" = 2;
      "kernel.unprivileged_bpf_disabled" = 1;
      "kernel.yama.ptrace_scope" = 1;
    };
  };
  testBootMenuEditorIsOff = {
    expr = config.boot.loader.systemd-boot.editor;
    expected = false;
  };
  testKernelImageIsProtected = {
    expr = config.security.protectKernelImage;
    expected = true;
  };
}
