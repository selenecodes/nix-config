{
  forHosts,
  lib,
}:
forHosts ["gayming"] ({
  config,
  home,
  pkgs,
  hasPackage,
  ...
}: {
  # This test tests D-Bus package normalization to ensure the profile is scanned once without a second Ghostty registration.
  testDesktopBusDeduplicatesProfilesAndOmitsGhostty = {
    expr = map lib.getName config.services.dbus.packages == ["desktop-dbus"] && !(hasPackage pkgs.ghostty home.dbus.packages);
    expected = true;
  };
})
