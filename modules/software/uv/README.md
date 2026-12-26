# Add a uv tool

Create `tools/<package-name>.nix` and add the PyPI package name to
`programs.uv.tool.packages`. Use one file per tool.

`import-tree` loads the file automatically. The configuration installs the
package with `uv tool install`. Change `default.nix` to configure uv itself.
