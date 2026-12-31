{lib}: let
  provider = import ../../../../lib/ai/basalt {inherit lib;};
in {
  # This test tests gateway key scoping to ensure inactive models cannot receive traffic.
  testBasaltKeyRoutesOnlyToActiveModel = {
    expr = (builtins.head provider.bifrost.keys).models;
    expected = [provider.activeModel.name];
  };
}
