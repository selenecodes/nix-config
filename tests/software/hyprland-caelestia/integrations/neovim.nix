{
  forHosts,
  lib,
}:
forHosts "linux" ({home, ...}: {
  # This test tests editor theme generation to ensure the selected colorscheme has a matching Lua file.
  testNeovimLoadsCaelestiaColors = {
    expr = home.xdg.configFile ? "nvim/colors/caelestia.lua" && lib.hasInfix "colorscheme(\"caelestia\")" home.programs.neovim.initLua;
    expected = true;
  };
})
