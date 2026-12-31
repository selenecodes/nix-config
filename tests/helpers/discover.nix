# Finds every test file. Its name is its path without the suffix, such as `unit/modules/software/zed`,
# so names are unique and nothing has to be registered.
{lib}: let
  files = map toString (lib.concatMap lib.filesystem.listFilesRecursive [../unit ../integration ../repository]);
  isVm = lib.hasSuffix ".vm.nix";
  named = suffix: matches:
    builtins.listToAttrs (map (file:
        lib.nameValuePair (lib.removeSuffix suffix (lib.removePrefix "${toString ../.}/" file)) file)
      matches);
in {
  evaluation = named ".nix" (builtins.filter (file: lib.hasSuffix ".nix" file && !isVm file) files);
  vm = named ".vm.nix" (builtins.filter isVm files);
}
