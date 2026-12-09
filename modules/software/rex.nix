_: let
  version = "1.0.0-2275";
in {
  repository.features = [
    {
      darwin = {
        targets = ["studio"];
        module = {pkgs, ...}: {
          environment.systemPackages = [
            (pkgs.stdenvNoCC.mkDerivation {
              pname = "rex";
              inherit version;

              src = pkgs.fetchurl {
                url = "https://blob.superlogical.com/public/rex-app/stable/Rex-${version}.dmg";
                hash = "sha256-bDkZ7sG1zKglqY/LvMSTadlmOuCRzz7IHbShTUCkbb0=";
              };

              nativeBuildInputs = [pkgs._7zz pkgs.makeBinaryWrapper];
              sourceRoot = "Rex";
              dontConfigure = true;
              dontBuild = true;
              # Preserve the vendor's signed app bundle.
              dontFixup = true;

              installPhase = ''
                runHook preInstall
                mkdir -p "$out/Applications" "$out/bin"
                cp -R Rex.app "$out/Applications/"
                makeWrapper "$out/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex" "$out/bin/rex"
                runHook postInstall
              '';

              meta = {
                description = "Superlogical terminal and multiplexer";
                homepage = "https://www.superlogical.com/rex";
                license = pkgs.lib.licenses.unfree;
                platforms = pkgs.lib.platforms.darwin;
                sourceProvenance = [pkgs.lib.sourceTypes.binaryNativeCode];
                mainProgram = "rex";
                mainDarwinApp = "Rex.app";
              };
            })
          ];
        };
      };
    }
  ];
}
