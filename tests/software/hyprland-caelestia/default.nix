_: let
  helper = (import ../../../modules/software/hyprland-caelestia/default.nix {})._module.args.hyprlandCaelestia;
in {
  # This test tests paired desktop facets to ensure both layers select exactly the Linux hosts.
  testShellAndSystemShareBothLinuxTargets = {
    expr = (helper.nixos {}).nixos.targets ++ (helper.homeManager {}).homeManager.targets;
    expected = ["gayming" "rwslaptop" "gayming" "rwslaptop"];
  };
}
