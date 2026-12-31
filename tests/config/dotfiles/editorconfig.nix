{forHosts}:
forHosts "all" ({home, ...}: {
  # This test tests shared indentation to ensure editors produce consistent whitespace.
  testEditorConfigUsesTwoSpaces = {
    expr = home.editorconfig.settings."*".indent_size;
    expected = 2;
  };
})
