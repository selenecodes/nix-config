{forHosts}:
forHosts "linux" ({
  config,
  home,
  ...
}: {
  # This test tests directory associations to ensure opening a folder uses the installed file manager.
  testThunarHandlesDirectories = {
    expr = config.programs.thunar.enable && builtins.elem "thunar.desktop" home.xdg.mimeApps.defaultApplications."inode/directory";
    expected = true;
  };
})
