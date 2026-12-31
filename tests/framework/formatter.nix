{lib}: let
  system = (import ../../modules/framework/formatter.nix {}).perSystem {
    pkgs = {
      writeShellApplication = lib.id;
      alejandra = "alejandra";
    };
  };
in {
  # This test tests argument forwarding to ensure bare nix fmt reads the checkout instead of
  # stdin.
  testFormatterDefaultsToCurrentDirectoryAndForwardsPaths = {
    expr =
      lib.hasInfix ''
        if [ "$#" -eq 0 ]; then
          set -- .
        fi
        exec alejandra "$@"
      ''
      system.formatter.text;
    expected = true;
  };
}
