# A Markdown page per host with every `myConfig` option, for `just option-docs`.
# The build fails when an option has no description.
{
  lib,
  self,
  ...
}: {
  perSystem = {
    pkgs,
    system,
    ...
  }: let
    page = host: let
      inherit (host.options.home-manager) users;
      docs = pkgs.nixosOptionsDoc {
        options = {
          inherit (host.options) myConfig;
          home-manager.users = {inherit (users.type.getSubOptions users.loc) myConfig;};
        };
        # Link to the file in this repository, not to its copy in the Nix store. A declaration is
        # that copy, followed by ", via option repository.features...".
        transformOptions = option:
          option
          // {
            declarations =
              map (declaration: let
                file = builtins.head (lib.splitString ", via option " (toString declaration));
                name = lib.removePrefix "${self}/" file;
              in {
                inherit name;
                url = "https://github.com/selenecodes/nix-config/blob/main/${name}";
              })
              option.declarations;
          };
      };
    in
      docs.optionsCommonMark;
    nativeHosts = lib.filterAttrs (_: host: host.pkgs.stdenv.hostPlatform.system == system) (self.nixosConfigurations // self.darwinConfigurations);
    option-docs = pkgs.linkFarm "option-docs" (lib.mapAttrs' (name: host: lib.nameValuePair "${name}.md" (page host)) nativeHosts);
  in {
    packages = {inherit option-docs;};
    checks = {inherit option-docs;};
  };
}
