# The Bifrost and Basalt modules with fake packages, so that a test can read the generated scripts.
{lib}: let
  pkgs =
    (lib.genAttrs ["docker" "coreutils" "curl" "bash" "socat" "systemd" "jq"] (name: "/pkgs/${name}"))
    // {
      fetchFromGitHub = _: "/basalt-source";
      writeShellScript = _: text: text;
      writeText = _: text: text;
      writeShellScriptBin = name: text: {inherit name text;};
    };
  bifrostFeature =
    builtins.head
    (import ../../modules/software/bifrost.nix {
      inherit lib;
      inputs = {};
    }).repository.features;
  bifrostFor = hostName:
    bifrostFeature.nixos.module {
      config = {
        networking = {inherit hostName;};
        myConfig.user.name = "test";
        users.users.test = {
          name = "test";
          home = "/home/test";
        };
        sops.secrets = lib.genAttrs ["BIFROST_ADMIN_PASSWORD" "GITLAB_PAT" "SIGRID_MCP_TOKEN"] (name: {path = "/run/secrets/${name}";});
      };
      pkgs =
        pkgs
        // {
          python3 = {
            type = "derivation";
            outPath = "/pkgs/python3";
            name = "python3";
            meta.mainProgram = "python3";
          };
          writeShellScript = _: text: text;
        };
    };
in {
  inherit pkgs bifrostFor;
}
