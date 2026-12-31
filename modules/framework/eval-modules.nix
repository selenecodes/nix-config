{lib, ...}: {
  _module.args.evalModulesModule = evalModulesArg: let
    cfg = evalModulesArg.config;
  in {
    options = {
      fn = lib.mkOption {
        description = "Platform evaluator supplied by the host adapter. Accepts system arguments and a module list.";
        internal = true;
        type = lib.types.functionTo lib.types.attrs;
      };
      module = lib.mkOption {
        description = "Host configuration merged with matching feature modules before system evaluation.";
        type = lib.types.deferredModule;
      };
      args = lib.mkOption {
        description = "Additional named arguments passed to the platform evaluator. The adapter supplies the modules list.";
        default = {};
        example = {system = "x86_64-linux";};
        type = lib.types.lazyAttrsOf lib.types.anything;
      };
      evaluation = lib.mkOption {
        description = "Evaluated platform output exported by the flake. Derived from the merged host module and evaluator arguments.";
        internal = true;
        defaultText = lib.literalExpression "fn (args // { modules = [ module ]; })";
        readOnly = true;
        type = lib.types.attrs;
        default = cfg.fn (
          cfg.args
          // {
            modules = [cfg.module];
          }
        );
      };
    };
  };
}
