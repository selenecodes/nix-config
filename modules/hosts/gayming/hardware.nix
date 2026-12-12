# CPU and firmware for gayming
_: {
  nixos.configurations.gayming.module = {
    config,
    lib,
    ...
  }: {
    hardware = {
      # Swap for intel.updateMicrocode if using Intel
      cpu.amd.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;

      enableAllFirmware = true;
      enableRedistributableFirmware = true;
      graphics.enable32Bit = true;
      nvidia = {
        powerManagement.finegrained = false;
        open = true;
        # Keep this pin host-local so each machine can upgrade or roll back independently.
        # Update guide: https://github.com/izaac/nixos-config/blob/main/docs/nvidia-driver-updates.md
        # Package source: https://github.com/NixOS/nixpkgs/blob/nixos-unstable/pkgs/os-specific/linux/nvidia-x11/default.nix
        package = config.boot.kernelPackages.nvidiaPackages.mkDriver {
          version = "620.85.02";
          sha256_64bit = "sha256-fk2KHmkMo9S5vVZQ0ZRQuGTvlw600Kizp038uEOV5TQ=";
          sha256_aarch64 = "sha256-h30YwEDEoCJG7wpY3zQ9xgajWTrbn8NCvEnm/Tb4vfI=";
          openSha256 = "sha256-pMAfJikevW482raBJdRBfqMwP9tJemA2znTVJRumPCo=";
          settingsSha256 = "sha256-FNI2CPrH4Bwde4lHH4jiR8veuZLkz9mzJqnYfRRkMws=";
          persistencedSha256 = "sha256-VpnStvOPKS7teaUY3enObBuDSaS4F1p71ZyXBV8T8as=";
        };
      };
    };

    # 75% power limit (RTX 5090 TDP = 575W -> 431W)
    # systemd.services.nvidia-power-limit = {
    #   enable = false;
    #   description = "NVIDIA GPU 75% power limit";
    #   wantedBy = ["multi-user.target"];
    #   after = ["nvidia-persistenced.service"];
    #   serviceConfig = {
    #     Type = "oneshot";
    #     RemainAfterExit = true;
    #     ExecStart = "${config.hardware.nvidia.package.bin}/bin/nvidia-smi -pl 431";
    #   };
    # };
  };
}
