{
  forHosts,
  lib,
}:
forHosts ["gayming"] ({config, ...}: let
  modprobeLines = lib.splitString "\n" config.boot.extraModprobeConfig;
  isBlocked = name: lib.any (lib.hasPrefix "install ${name} ") modprobeLines;
in {
  # This test tests module blocking rules to ensure unused protocol handlers cannot autoload.
  testUnusedKernelModulesAreBlocked = {
    expr = builtins.filter (name: !(isBlocked name)) ["algif_aead" "firewire_core" "minix" "n_gsm" "qnx4" "qnx6" "rds" "sctp" "tipc" "ufs"];
    expected = [];
  };
  # This test tests Bluetooth crypto dependencies to ensure hardening does not disable pairing.
  testBluetoothCryptoModulesStayAvailable = {
    expr = builtins.filter isBlocked ["af_alg" "algif_hash" "algif_skcipher"];
    expected = [];
  };
  # This test tests AMD virtualization settings to ensure guests cannot expose another
  # virtualization layer.
  testNestedVirtualizationIsOff = {
    expr = lib.elem "options kvm_amd nested=0" modprobeLines;
    expected = true;
  };
  # This test tests kernel hardening values to ensure unprivileged processes have limited access
  # to kernel internals.
  testKernelRestrictsBpfPointersTracingAndLineDisciplines = {
    expr = lib.getAttrs ["dev.tty.ldisc_autoload" "kernel.io_uring_disabled" "kernel.kptr_restrict" "kernel.unprivileged_bpf_disabled" "kernel.yama.ptrace_scope"] config.boot.kernel.sysctl;
    expected = {
      "dev.tty.ldisc_autoload" = 0;
      "kernel.io_uring_disabled" = 1;
      "kernel.kptr_restrict" = 2;
      "kernel.unprivileged_bpf_disabled" = 1;
      "kernel.yama.ptrace_scope" = 1;
    };
  };
  # This test tests boot editor access to ensure the boot menu cannot edit kernel arguments.
  testBootMenuEditorIsOff = {
    expr = config.boot.loader.systemd-boot.editor;
    expected = false;
  };
  # This test tests kernel image protection to ensure the running kernel cannot be replaced via
  # kexec.
  testKernelImageIsProtected = {
    expr = config.security.protectKernelImage;
    expected = true;
  };
})
