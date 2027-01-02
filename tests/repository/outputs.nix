{
  lib,
  self,
}: let
  nixosNames = builtins.attrNames self.nixosConfigurations;
  darwinNames = builtins.attrNames self.darwinConfigurations;
in {
  # This test tests the NixOS outputs of the flake to ensure the tests that loop over these hosts do
  # not pass because there are none.
  testFlakeHasNixosConfigurations = {
    expr = nixosNames != [];
    expected = true;
  };
  # This test tests the nix-darwin outputs of the flake to ensure the tests that loop over these hosts
  # do not pass because there are none.
  testFlakeHasDarwinConfigurations = {
    expr = darwinNames != [];
    expected = true;
  };
  # This test tests the host names of both platforms to ensure a feature target always means exactly
  # one host.
  testHostNamesAreUniqueAcrossPlatforms = {
    expr = lib.intersectLists nixosNames darwinNames;
    expected = [];
  };
}
