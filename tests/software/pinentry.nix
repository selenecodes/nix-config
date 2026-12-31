{
  forHosts,
  lib,
}:
forHosts "all" ({
  config,
  pkgs,
  darwin,
  hasPackage,
  ...
}: {
  # This test tests passphrase prompts to ensure GPG can request credentials graphically.
  testPinentryUsesNativeDialog = {
    expr =
      if darwin
      then lib.any (brew: brew.name == "pinentry-mac") config.homebrew.brews
      else hasPackage pkgs.pinentry-qt config.environment.systemPackages;
    expected = true;
  };
})
