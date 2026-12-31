{
  forHosts,
  lib,
}:
forHosts "linux" ({home, ...}: {
  # This test tests shell initialization to ensure fresh sessions tolerate missing color sequences.
  testZshGuardsPaletteLoading = {
    expr = lib.hasInfix ''if [[ -r "$HOME/.local/state/caelestia/sequences.txt" ]]'' home.programs.zsh.initContent;
    expected = true;
  };
})
