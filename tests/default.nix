# Loads every suite in unit/. A file is a suite, and its path is its name:
# unit/modules/software/git.nix becomes `modules.software.git`.
{
  lib,
  self,
  # The sandboxed check has no network access and cannot build the themes of a host.
  includeSystemEvaluation ? true,
  # Only load the hosts of this system. Null loads all hosts.
  evaluationSystem ? null,
}: let
  allHosts = self.nixosConfigurations // self.darwinConfigurations;
  isNative = host: evaluationSystem == null || host.pkgs.stdenv.hostPlatform.system == evaluationSystem;
  native = lib.filterAttrs (_: isNative);
  args =
    {
      inherit lib self includeSystemEvaluation;
      hosts = native allHosts;
      nixosHosts = native self.nixosConfigurations;
      darwinHosts = native self.darwinConfigurations;
    }
    // native allHosts;

  # A suite asks for what it needs by name. One that asks for a host, such as `{gayming}:`,
  # is empty on systems that cannot evaluate that host.
  load = file: _: let
    suite = import file;
    wanted = builtins.functionArgs suite;
    foreignHosts = builtins.removeAttrs allHosts (builtins.attrNames args.hosts);
  in
    if builtins.intersectAttrs wanted foreignHosts != {}
    then {}
    else suite (builtins.intersectAttrs wanted args);
in
  lib.packagesFromDirectoryRecursive {
    directory = ./unit;
    callPackage = load;
  }
