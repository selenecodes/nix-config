{lib}: let
  catalog = import ../../lib/ai {inherit lib;};
  topology = import ../../lib/ai/topology.nix;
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
  bifrostModule = bifrostFor "gayming";
in {
  # This test tests gateway compatibility to ensure clients use the correct local protocol and
  # alias.
  testBifrostUsesOpenAICompatibleBasalt = {
    expr = {
      url = catalog.bifrost.providers.basalt.network_config.base_url;
      base = catalog.bifrost.providers.basalt.custom_provider_config.base_provider_type;
      inherit (builtins.head catalog.bifrost.providers.basalt.keys) models;
    };
    expected = {
      url = "http://gayming:8000";
      base = "openai";
      models = ["muse-glimmer-1.5:30b"];
    };
  };
  # This test tests provider serialization to ensure the generated launcher includes local
  # inference.
  testBifrostDeploymentIncludesBasalt = {
    expr = lib.hasInfix (builtins.toJSON catalog.bifrost.providers.basalt) (lib.last bifrostModule.config.contents).systemd.services.bifrost-compose.serviceConfig.ExecStart;
    expected = true;
  };
  # This test tests subagent deployment to ensure routing survives serialization into the startup
  # command.
  testBifrostDeploymentIncludesSubagentRoute = {
    expr = lib.hasInfix (builtins.toJSON (lib.importJSON ../../docker/stacks/bifrost/docker/bifrost/config.json).governance.routing_rules) (lib.last bifrostModule.config.contents).systemd.services.bifrost-compose.serviceConfig.ExecStart;
    expected = true;
  };
  # This test tests container host resolution to ensure local and remote containers reach the same
  # inference host.
  testEgressProxyResolvesGayming = let
    startFor = host: (lib.last (bifrostFor host).config.contents).systemd.services.bifrost-compose.serviceConfig.ExecStart;
  in {
    expr = {
      local = lib.hasInfix "export BASALT_ADDRESS=host-gateway" (startFor "gayming");
      remote = lib.hasInfix "export BASALT_ADDRESS=${topology.gayming.address}" (startFor "rwslaptop");
      compose = lib.hasInfix "gayming:\${BASALT_ADDRESS:?" (builtins.readFile ../../docker/stacks/bifrost/compose.yml);
    };
    expected = {
      local = true;
      remote = true;
      compose = true;
    };
  };
}
