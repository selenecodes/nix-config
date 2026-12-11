# Zen kernel + boot + memory config for gayming
_: {
  nixos.configurations.gayming.module = {pkgs, ...}: {
    boot = {
      # Zen kernel — performance-oriented, good fit for gaming/desktop
      kernelPackages = pkgs.linuxPackages_zen;
      kernelParams = ["quiet"];

      loader = {
        systemd-boot = {
          enable = true;
          configurationLimit = 5;
          memtest86.enable = true;
        };
        efi.canTouchEfiVariables = true;
      };

      kernel.sysctl = {
        # zram swap is cheap compressed RAM, so prefer it over dropping file cache.
        "vm.swappiness" = 180;
        "vm.page-cluster" = 0;
      };
    };

    # zram compressed swap (reduces disk I/O, good for gaming)
    zramSwap = {
      enable = true;
      algorithm = "zstd";
    };
  };
}
