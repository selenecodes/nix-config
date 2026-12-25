{
  host,
  disk,
}: {inputs, ...}: let
  gaming = host == "gayming";
in {
  nixos.configurations.${host}.module = {
    config,
    lib,
    modulesPath,
    ...
  }: {
    imports =
      [
        (modulesPath + "/installer/scan/not-detected.nix")
        inputs.disko.nixosModules.disko
        (import ./layout.nix {inherit disk host;})
      ]
      ++ lib.optionals gaming [
        inputs.impermanence.nixosModules.impermanence
        ./rollback.nix
        ./home.nix
        ./hardening.nix
      ];
    nixpkgs.hostPlatform = "x86_64-linux";
    boot.initrd.availableKernelModules =
      ["nvme" "xhci_pci" "ahci" "usbhid" "sd_mod" "usb_storage"]
      ++ lib.optionals (!gaming) ["thunderbolt" "rtsx_pci_sdmmc"];
    boot.kernelModules = [
      (
        if gaming
        then "kvm-amd"
        else "kvm-intel"
      )
    ];
    hardware.cpu.intel.updateMicrocode = lib.mkIf (!gaming) (lib.mkDefault config.hardware.enableRedistributableFirmware);
    users.mutableUsers = lib.mkIf gaming false;
    users.users.selene.hashedPasswordFile = "/persist/private/selene.hash";
    sops.age.keyFile = lib.mkForce "/persist/private/age.txt";
  };
}
