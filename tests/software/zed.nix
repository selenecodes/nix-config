{
  lib,
  forHosts,
}:
forHosts "all" ({
  host,
  darwin,
  ...
}: let
  inherit (host.config.home-manager.users.selene) programs;
in
  {
    # This test tests graphical editor selection to ensure only one graphical editor claims the
    # desktop.
    testZedReplacesVscode = {
      expr = programs.zed-editor.enable && !programs.vscode.enable;
      expected = true;
    };
  }
  // (
    if darwin
    then {
      # This test tests macOS cask ownership to ensure Homebrew owns the only Studio installation.
      testStudioInstallsZedCask = {
        expr = {
          cask = lib.any (cask: cask.name == "zed") host.config.homebrew.casks;
          noNixPackage = host.config.home-manager.users.selene.programs.zed-editor.package == null;
        };
        expected = {
          cask = true;
          noNixPackage = true;
        };
      };
    }
    else {
      # This test tests Linux editor packaging to ensure Linux activation has a managed editor
      # binary.
      testZedUsesNixPackage = {
        expr = host.config.home-manager.users.selene.programs.zed-editor.package != null;
        expected = true;
      };
    }
  ))
