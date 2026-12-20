# `nix fmt` formats the repository with the same tool as `just format`.
_: {
  perSystem = {pkgs, ...}: {
    formatter = pkgs.alejandra;
  };
}
