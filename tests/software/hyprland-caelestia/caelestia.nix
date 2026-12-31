{forHosts}:
forHosts "linux" ({home, ...}: {
  # This test tests desktop shell activation to ensure Hyprland sessions have a status area.
  testLinuxHomesEnableCaelestia = {
    expr = home.programs.caelestia.enable;
    expected = true;
  };
})
