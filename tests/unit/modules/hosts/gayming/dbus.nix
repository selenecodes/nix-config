{
  lib,
  gayming,
}: let
  inherit (gayming) config pkgs;
  home = config.home-manager.users.selene;
in {
  # The module changes these two upstream options. An update of either one can undo that silently.
  testBusScansOneMergedProfile = {
    expr = map lib.getName config.services.dbus.packages;
    expected = ["desktop-dbus"];
  };
  testGhosttyIsNotRegisteredTwice = {
    expr = lib.elem pkgs.ghostty.outPath (map (package: package.outPath) home.dbus.packages);
    expected = false;
  };
}
