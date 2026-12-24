# These tests only read options, so they also run on Linux. Do not read postActivation
# or home-manager here: those need theme files that only build on macOS.
{
  lib,
  self,
}: let
  inherit (self.darwinConfigurations.studio) config;
  checks = config.system.activationScripts.securityChecks.text;
in {
  testFirewallIsOnWithoutBlockingSignedApps = {
    expr = lib.getAttrs ["enable" "blockAllIncoming" "allowSigned" "allowSignedApp" "enableStealthMode"] config.networking.applicationFirewall;
    expected = {
      enable = true;
      blockAllIncoming = false;
      allowSigned = true;
      allowSignedApp = true;
      enableStealthMode = true;
    };
  };
  testTouchIdNeverReplacesTheSudoPassword = {
    # `sufficient` and `optional` let sudo continue to the password when they fail.
    expr = map (line: lib.take 2 (lib.filter (word: word != "") (lib.splitString " " line))) (
      lib.filter (line: line != "") (lib.splitString "\n" config.security.pam.services.sudo_local.text)
    );
    expected = [["auth" "optional"] ["auth" "sufficient"]];
  };
  testSudoAsksAgainSoon = {
    expr = lib.elem "Defaults timestamp_timeout=1" (lib.splitString "\n" config.security.sudo.extraConfig);
    expected = true;
  };
  testSecurityUpdatesInstallThemselves = {
    expr = config.system.defaults.CustomSystemPreferences."/Library/Preferences/com.apple.SoftwareUpdate";
    expected = {
      AutomaticCheckEnabled = true;
      AutomaticDownload = true;
      CriticalUpdateInstall = true;
      ConfigDataInstall = true;
    };
  };
  testGuestLoginIsOff = {
    expr = config.system.defaults.loginwindow.GuestEnabled;
    expected = false;
  };
  testSshServerIsLeftAlone = {
    expr = config.services.openssh.enable;
    expected = null;
  };
  testChecksCannotStopActivation = {
    expr = lib.hasSuffix ") || true\n" checks;
    expected = true;
  };
  testFileVaultIsOnlyChecked = {
    expr = lib.hasInfix "fdesetup status" checks && !(lib.hasInfix "fdesetup enable" checks);
    expected = true;
  };
}
