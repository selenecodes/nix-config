# Add a tool with uv

1. Create `tools/<package-name>.nix`. Use the PyPI package name in the file name.
2. Add the PyPI package name to `programs.uv.tool.packages` in that file.

Use a separate file for each tool. The `import-tree` module loads each file automatically.
The configuration uses `uv tool install` to install the package.

To change the settings for uv itself, edit `default.nix`.
