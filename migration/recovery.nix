let
  inherit ((builtins.getFlake (toString ../.)).inputs) nixpkgs;
  recovery = nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = [
      (nixpkgs + "/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix")
      ({pkgs, ...}: {
        environment = {
          systemPackages = with pkgs; [cryptsetup e2fsprogs clevis];
          etc."migration/convert.sh".source = ./convert.sh;
          etc."migration/README.md".source = ./README.md;
        };
      })
    ];
  };
in
  recovery.config.system.build.isoImage
