let
  pkgs = (builtins.getFlake (toString ../.)).nixosConfigurations.gayming.pkgs;
  serve = pkgs.writeShellScript "serve-tang" ''
    set -eu
    umask 077
    exec ${pkgs.socat}/bin/socat TCP4-LISTEN:7654,reuseaddr,fork,max-children=32 EXEC:"${pkgs.tang}/libexec/tangd /keys"
  '';
in
  pkgs.dockerTools.buildLayeredImage {
    name = "gayming-tang";
    tag = "local";
    contents = [pkgs.tang pkgs.curl pkgs.coreutils];
    config = {
      User = "7654:7654";
      Cmd = ["${serve}"];
      Env = ["PATH=/bin"];
    };
  }
