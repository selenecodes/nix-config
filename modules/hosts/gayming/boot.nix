# Zen kernel + boot + memory config for gayming
_: {
  nixos.configurations.gayming.module = {pkgs, ...}: {
    # This desktop only suspends. Protect the kernel image and disable hibernation.
    security.protectKernelImage = true;

    boot = {
      # Zen kernel — performance-oriented, good fit for gaming/desktop
      kernelPackages = pkgs.linuxPackages_zen;
      # Guests on this desktop do not need nested virtualization.
      extraModprobeConfig = "options kvm_amd nested=0";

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
  };
}
