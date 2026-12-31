{forHosts}:
forHosts "all" ({home, ...}: {
  # This test tests obsidian activation to ensure the notes application follows the managed profile.
  testHomeManagerEnablesObsidian = {
    expr = home.programs.obsidian.enable;
    expected = true;
  };
})
