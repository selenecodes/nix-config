{forHosts}:
forHosts "linux" ({
  config,
  pkgs,
  hasPackage,
  name,
  ...
}: {
  # This test tests Discord packaging to ensure Krisp receives the signed binary only on the gaming desktop.
  testOnlyGamingDesktopInstallsUnmodifiedDiscord = {
    expr = hasPackage (pkgs.discord.override {useFHSEnv = true;}) config.environment.systemPackages;
    expected = name == "gayming";
  };
})
