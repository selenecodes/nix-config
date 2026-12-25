# openshelld: the OpenShell gateway with the microVM driver and the policy supervisor built in.
#
# Built from source, because upstream publishes no stable binary with the VM driver.
# This Desktop commit pins OpenShell v0.1.14; `default.nix` fetches the matching CLI and guest binary.
{
  lib,
  aws-lc,
  rustPlatform,
  fetchFromGitHub,
  cmake,
  perl,
  pkg-config,
  protobuf,
  pkgsStatic,
  runCommand,
  sqlite,
  z3,
  zstd,
}: let
  # The driver unpacks images inside the guest with this static binary.
  guestTools = runCommand "openshell-guest-tools" {nativeBuildInputs = [zstd];} ''
    mkdir $out
    zstd -19 ${pkgsStatic.umoci}/bin/umoci -o $out/umoci.zst
  '';
in
  rustPlatform.buildRustPackage {
    pname = "openshelld";
    version = "0.1.14";

    src = fetchFromGitHub {
      owner = "ai-openshell";
      repo = "desktop";
      rev = "a3843cb1cce87f50683cc5cda7e37bec01b6697a";
      hash = "sha256-NCwF7zsptbTGw5684IdB/MF+lL+JfYJZTNbFFWq21Cw=";
    };
    cargoHash = "sha256-wnPgu6u3M/ZZ1FKPdy7LbJ+Da09qswzCry1QDd4IET4=";

    nativeBuildInputs = [cmake perl pkg-config protobuf rustPlatform.bindgenHook];
    buildInputs = [aws-lc sqlite z3];
    dontUseCmakeConfigure = true;

    # No Docker or Podman driver, and no telemetry code at all.
    buildNoDefaultFeatures = true;
    buildFeatures = ["driver-vm" "supervisor"];
    cargoBuildFlags = ["-p" "openshell-desktop" "--bin" "openshelld"];

    env.OPENSHELL_VM_RUNTIME_COMPRESSED_DIR = guestTools;

    # Upstream's tests need KVM, containers and network access.
    doCheck = false;

    meta = {
      description = "OpenShell gateway with the microVM driver";
      homepage = "https://github.com/ai-openshell/desktop";
      license = lib.licenses.asl20;
      mainProgram = "openshelld";
      platforms = ["x86_64-linux"];
    };
  }
