# OpenShell for the agent sandbox: the gateway, the command line tool and the parts of the guest.
# See: https://github.com/ai-openshell/openshell
{
  pkgs,
  # Source of ai-openshell/sandbox-kernels.
  kernelSource,
}: let
  # Must be the OpenShell version that gateway.nix builds.
  version = "0.1.14";

  # Upstream's static binaries, so there is nothing to patch.
  release = name: hash:
    pkgs.stdenvNoCC.mkDerivation {
      pname = name;
      inherit version;
      src = pkgs.fetchurl {
        url = "https://github.com/ai-openshell/openshell/releases/download/v${version}/${name}-x86_64-unknown-linux-musl.tar.gz";
        inherit hash;
      };
      sourceRoot = ".";
      installPhase = "install -Dm755 ${name} $out/bin/${name}";
      dontFixup = true;
      meta = {
        homepage = "https://github.com/ai-openshell/openshell";
        license = pkgs.lib.licenses.asl20;
        mainProgram = name;
        platforms = ["x86_64-linux"];
        sourceProvenance = [pkgs.lib.sourceTypes.binaryNativeCode];
      };
    };
in {
  cli = release "openshell" "sha256-InzfjMLwJEEALopNWoUpKswu4tyDRGIz5vFPV/ZNv7s=";
  guest = release "openshell-sandbox" "sha256-Zni20N8DdGkJnRoYn1N9wH+2ho+M55qwkH4g4jgt4Hk=";
  gateway = pkgs.callPackage ./gateway.nix {};
  # A small guest kernel without modules, user namespaces or a network card driver.
  kernel = pkgs.callPackage "${kernelSource}/linux-lts/package.nix" {linux = pkgs.linux_6_18;};
  image = pkgs.callPackage ./image.nix;
}
