{
  inputs,
  options,
  lib,
  ...
}: let
  systems = ["x86_64-linux" "aarch64-darwin"];
  flattenInput = ancestors: name: input:
    lib.optionals (!(builtins.elem input.outPath ancestors)) (
      [
        {
          inherit name;
          value = input.outPath;
        }
      ]
      ++ lib.concatLists (lib.mapAttrsToList (
        childName: child: flattenInput (ancestors ++ [input.outPath]) "${name}/${childName}" child
      ) (input.inputs or {}))
    );
  testInputs = builtins.listToAttrs (
    lib.concatLists (lib.mapAttrsToList (flattenInput []) (builtins.removeAttrs inputs ["self"]))
  );
in {
  imports = [inputs.nix-unit.modules.flake.default];

  inherit systems;
  flake.tests =
    {
      unit = import ../../scripts/tests.nix {
        inherit lib;
        inherit (inputs) self;
      };
    }
    // lib.genAttrs systems (system:
      import ../../scripts/tests.nix {
        inherit lib;
        inherit (inputs) self;
        evaluationSystem = system;
      });

  perSystem = {
    pkgs,
    system,
    ...
  }: let
    inherit (inputs) self;
    testPython = pkgs.python3.withPackages (python: with python; [pytest pytest-cov anyio mcp httpx2 truststore]);
    nativeHosts = lib.filterAttrs (_: host: host.pkgs.stdenv.hostPlatform.system == system);
    documents = import ../../scripts/options.nix {
      inherit lib pkgs;
      framework = {inherit (options) nixos darwin repository;};
      hosts = nativeHosts (self.nixosConfigurations // self.darwinConfigurations);
    };
    optionDocs = pkgs.linkFarm "repository-options" (lib.concatLists (lib.mapAttrsToList (name: docs: [
        {
          name = "${name}.md";
          path = docs.optionsCommonMark;
        }
        {
          name = "${name}.json";
          path = "${docs.optionsJSON}/share/doc/nixos/options.json";
        }
      ])
      documents));
    evaluationCheck = name: drvPath:
      assert builtins.isString drvPath;
        pkgs.runCommand name {} "touch $out";
  in {
    nix-unit = {
      package = pkgs.nix-unit;
      enableSystemAgnostic = false;
      tests = import ../../scripts/tests.nix {
        inherit lib self;
        includeSystemEvaluation = false;
      };
      # Include nested inputs so sandboxed tests never fetch dependencies.
      inputs = testInputs;
    };
    # Evaluate full systems in the outer evaluator, where generated theme
    # files can be realised. Only evaluate native hosts: theme generation can
    # require platform-specific builds even with --no-build.
    checks =
      lib.mapAttrs' (name: host:
        lib.nameValuePair "eval-nixos-${name}" (
          evaluationCheck "eval-nixos-${name}" host.config.system.build.toplevel.drvPath
        ))
      (nativeHosts self.nixosConfigurations)
      // lib.mapAttrs' (name: host:
        lib.nameValuePair "eval-darwin-${name}" (
          evaluationCheck "eval-darwin-${name}" host.system.drvPath
        ))
      (nativeHosts self.darwinConfigurations)
      // {
        option-docs = optionDocs;
        python-runtime =
          pkgs.runCommand "python-runtime-check" {
            nativeBuildInputs = [testPython];
          } ''
            cp -R ${../..} source
            chmod -R u+w source
            cd source
            export HOME=$TMPDIR
            pytest
            mkdir -p $out
            cp coverage.xml $out/
          '';
      };
    packages = {
      inherit (pkgs) nix-unit;
      option-docs = optionDocs;
    };
    # Tests that boot virtual machines. They are not in `checks`, because they are too
    # slow for `just verify`. Run them with `just vm-test`.
    legacyPackages = lib.optionalAttrs (system == "x86_64-linux") {
      vm-tests = import ../../tests/vm {
        inherit lib pkgs;
        hostName = "gayming";
        hostConfig = self.nixosConfigurations.gayming.config;
        featureDefinitions = options.repository.features.definitionsWithLocations;
      };
    };
    devShells.default = pkgs.mkShell {
      packages = [pkgs.nix-unit testPython pkgs.uv];
    };
  };
}
