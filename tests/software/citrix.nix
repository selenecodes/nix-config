{
  lib,
  forHosts,
}:
forHosts "all" ({
  name,
  host,
  config,
  home,
  darwin,
  hasCask,
  ...
}: let
  disabled = (host.extendModules {modules = [{myConfig.citrix.enable = lib.mkForce false;}];}).config;
  installed = cfg: lib.any (p: lib.getName p == "citrix-workspace") cfg.environment.systemPackages;
  exception = cfg: builtins.elem "libsoup-2.74.3" (cfg.nixpkgs.config.permittedInsecurePackages or []);
in
  {
    # This test tests Citrix targeting to ensure only the laptop can opt into the Linux package.
    testCitrixLinuxOptionIsLaptopOnly = {
      expr = config.myConfig ? citrix;
      expected = name == "rwslaptop";
    };
  }
  // lib.optionalAttrs darwin {
    # This test tests Studio provisioning to ensure macOS receives its native client.
    testStudioUsesCitrixCask = {
      expr = hasCask "citrix-workspace";
      expected = true;
    };
  }
  // lib.optionalAttrs (name == "rwslaptop") {
    # This test tests the citrix default to ensure a fresh host must explicitly opt in.
    testCitrixDefaultsOffAndRejectsStringBooleans = {
      expr = let option = host.options.myConfig.citrix.enable; in [option.default (option.type.check "true")];
      expected = [false false];
    };
    # This test tests the ICA launcher to ensure NVIDIA sessions avoid the crashing native Wayland
    # path.
    testCitrixUsesX11WithExplicitLibraryException = {
      expr = installed config && exception config && lib.hasInfix "env -u WAYLAND_DISPLAY EGL_PLATFORM=x11" home.xdg.desktopEntries.wfica.exec;
      expected = true;
    };
    # This test tests opt-out to ensure the EOL library exception disappears with the client.
    testDisabledCitrixExcludesPackageAndInsecureLibrary = {
      expr = [(installed disabled) (exception disabled)];
      expected = [false false];
    };
  })
