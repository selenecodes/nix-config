{
  lib,
  self,
  includeSystemEvaluation ? true,
  evaluationSystem ? null,
}: let
  # Hosts that the current system can evaluate.
  nativeHosts =
    lib.filterAttrs (_: host:
      evaluationSystem == null || host.pkgs.stdenv.hostPlatform.system == evaluationSystem);
  args = {inherit lib self nativeHosts includeSystemEvaluation;};
in
  # Every suite gets the arguments that it asks for.
  lib.mapAttrs (_: file: let
    suite = import file;
  in
    suite (builtins.intersectAttrs (builtins.functionArgs suite) args))
  (import ./helpers/discover.nix {inherit lib;}).evaluation
