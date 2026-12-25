{disk}: {inputs, ...}: {
  nixos.configurations.gayming.module = {
    lib,
    modulesPath,
    ...
  }: {
    imports = [
      (modulesPath + "/installer/scan/not-detected.nix")
      inputs.disko.nixosModules.disko
      inputs.impermanence.nixosModules.impermanence
      (import ./layout.nix {inherit disk;})
      ./rollback.nix
      ./home.nix
      ./hardening.nix
    ];
    nixpkgs.hostPlatform = "x86_64-linux";
    boot.initrd.availableKernelModules = ["nvme" "xhci_pci" "ahci" "usbhid"];
    boot.kernelModules = ["kvm-amd"];
    users.mutableUsers = false;
    users.users.selene.hashedPasswordFile = "/persist/private/selene.hash";
    sops.age.keyFile = lib.mkForce "/persist/private/age.txt";
  };
}
