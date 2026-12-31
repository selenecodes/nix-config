# Compressed swap in RAM.
#
# Works the same with and without an ephemeral root (modules/config/security/impermanence.nix).
_: {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module = {
          config,
          lib,
          ...
        }: {
          options.myConfig.zram.enable =
            lib.mkEnableOption "compressed swap in RAM on NixOS using zstd and a logical capacity of half the physical memory"
            // {
              default = true;
              example = false;
            };

          config = lib.mkIf config.myConfig.zram.enable {
            # Nothing is written to a disk: there is no other swap and no writeback device.
            # See: https://docs.kernel.org/admin-guide/blockdev/zram.html
            zramSwap = {
              enable = true;
              # Compresses better than the faster lz4.
              algorithm = "zstd";
              # Used before any swap with a lower number.
              priority = 5;
              # Holds up to half the size of the RAM, for example 32 GiB with 64 GiB of RAM. Only
              # takes RAM when something is swapped out.
              memoryPercent = 50;
            };
          };
        };
      };
    }
  ];
}
