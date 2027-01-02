{
  lib,
  self,
}: let
  nixosNames = builtins.attrNames self.nixosConfigurations;
  darwinNames = builtins.attrNames self.darwinConfigurations;
in {
  testHasNixosOutputs = {
    expr = nixosNames != [];
    expected = true;
  };
  testHasDarwinOutputs = {
    expr = darwinNames != [];
    expected = true;
  };
  testOutputNamesAreGloballyUnique = {
    expr = lib.intersectLists nixosNames darwinNames;
    expected = [];
  };
}
