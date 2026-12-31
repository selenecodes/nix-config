# Compares both NixOS hosts with the same expected value.
{
  lib,
  self,
}: let
  hosts = lib.getAttrs ["gayming" "rwslaptop"] self.nixosConfigurations;
  onBoth = f: lib.mapAttrs (_: host: f host.config) hosts;
  both = value: lib.mapAttrs (_: _: value) hosts;
in {
  inherit hosts onBoth both;
}
