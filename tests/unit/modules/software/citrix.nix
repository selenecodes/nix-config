{
  lib,
  rwslaptop,
}: let
  citrixIn = config: {
    installed = lib.any (package: lib.getName package == "citrix-workspace") config.environment.systemPackages;
    allowsOldLibsoup = lib.elem "libsoup-2.74.3" (config.nixpkgs.config.permittedInsecurePackages or []);
  };
in {
  # The exception for an insecure library must disappear together with Citrix.
  testInsecureLibraryIsOnlyAllowedWithCitrix = {
    expr = {
      enabled = citrixIn (rwslaptop.extendModules {modules = [{myConfig.citrix.enable = lib.mkForce true;}];}).config;
      disabled = citrixIn (rwslaptop.extendModules {modules = [{myConfig.citrix.enable = lib.mkForce false;}];}).config;
    };
    expected = {
      enabled = {
        installed = true;
        allowsOldLibsoup = true;
      };
      disabled = {
        installed = false;
        allowsOldLibsoup = false;
      };
    };
  };
}
