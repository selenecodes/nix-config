{forHosts}:
forHosts "all" ({
  home,
  darwin,
  ...
}: {
  # This test tests photo tooling to ensure Linux profiles avoid macOS-only dependencies.
  testOnlyStudioInstallsOsxphotos = {
    expr = builtins.elem "osxphotos" home.programs.uv.tool.packages;
    expected = darwin;
  };
})
