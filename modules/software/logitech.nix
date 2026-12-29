_: {
  repository.features = [
    {
      nixos = {
        targets = ["gayming"];
        module = {
          hardware.logitech.wireless.enable = true;
          programs.solaar.enable = true;

          # hid-parser 0.1.0 requires flit_core < 4 until nixpkgs fixes its build input.
          nixpkgs.overlays = [
            (_: prev: {
              pythonPackagesExtensions =
                prev.pythonPackagesExtensions
                ++ [
                  (pyFinal: pyPrev: {
                    hid-parser = pyPrev.hid-parser.override {flit-core = pyFinal.flit-core_3;};
                  })
                ];
            })
          ];
        };
      };
      darwin = {
        targets = ["studio"];
        module.homebrew.casks = [
          "openlogi"
          # "logitech-g-hub"
        ];
      };
    }
  ];
}
