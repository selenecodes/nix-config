_: {
  repository.features = [
    {
      nixos = {
        targets = ["gayming" "rwslaptop"];
        module = {
          boot.tmp.useTmpfs = true;
          zramSwap = {
            enable = true;
            algorithm = "zstd";
            priority = 5;
            memoryPercent = 50;
          };
        };
      };
    }
  ];
}
