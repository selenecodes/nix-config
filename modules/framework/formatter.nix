# `nix fmt` formats the repository with the same tool as `just format`.
# Nix passes no paths to a bare `nix fmt`, and Alejandra then reads stdin, so
# default to the current directory.
_: {
  perSystem = {pkgs, ...}: {
    formatter = pkgs.writeShellApplication {
      name = "alejandra-flake";
      runtimeInputs = [pkgs.alejandra];
      text = ''
        if [ "$#" -eq 0 ]; then
          set -- .
        fi
        exec alejandra "$@"
      '';
    };
  };
}
