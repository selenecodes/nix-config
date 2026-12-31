{
  repository.features = [
    {
      nixos = {
        targets = ["rwslaptop"];
        module = {
          config,
          lib,
          pkgs,
          ...
        }: {
          options.myConfig.displaylink.enable = (lib.mkEnableOption "DisplayLink on the NixOS laptop, including the kernel-matched driver and boot service. Reboot after changing the kernel or driver") // {relatedPackages = ["displaylink"];};

          config = lib.mkIf config.myConfig.displaylink.enable {
            environment.systemPackages = [
              (pkgs.displaylink.override {linuxPackages = config.boot.kernelPackages;})
            ];
            services.xserver.videoDrivers = ["displaylink" "modesetting"];
            systemd.services.dlm.wantedBy = ["multi-user.target"];
          };
        };
      };
    }
  ];
}
