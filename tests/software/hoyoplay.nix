{forHosts}:
forHosts "linux" ({
  name,
  home,
  ...
}: {
  # This test tests Wine activation to ensure work profiles avoid game state.
  testOnlyGamingHomeInitializesWinePrefix = {
    expr = home.home.activation ? hoyoplayWinePrefix;
    expected = name == "gayming";
  };
})
