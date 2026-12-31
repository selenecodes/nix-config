{forHosts}:
forHosts "darwin" ({home, ...}: {
  # This test tests prompt colors to ensure Starship follows the desktop palette.
  testStudioUsesFrappePromptTheme = {
    expr = home.catppuccin.starship.enable && home.catppuccin.flavor == "frappe";
    expected = true;
  };
})
