{
  self,
  lib,
}: let
  nixosNames = builtins.attrNames self.nixosConfigurations;
  darwinNames = builtins.attrNames self.darwinConfigurations;
in {
  # This test tests NixOS output registration to ensure Linux host discovery cannot pass
  # vacuously.
  testFlakeExportsNixosHosts = {
    expr = nixosNames != [];
    expected = true;
  };
  # This test tests Darwin output registration to ensure macOS host discovery cannot pass
  # vacuously.
  testFlakeExportsDarwinHosts = {
    expr = darwinNames != [];
    expected = true;
  };
  # This test tests cross-platform host names to ensure host selection never resolves to two
  # platforms.
  testOutputNamesAreGloballyUnique = {
    expr = lib.intersectLists nixosNames darwinNames;
    expected = [];
  };
}
