{
  lib,
  self,
  includeSystemEvaluation ? true,
  evaluationSystem ? null,
}:
{
  featureTargeting = import ./unit/modules/framework/modules.nix {inherit lib;};
  configurations = import ./configurations.nix {inherit lib self includeSystemEvaluation evaluationSystem;};
  "unit/lib/ai/lib" = import ./unit/lib/ai/lib.nix {inherit lib;};
  "unit/lib/ai/default" = import ./unit/lib/ai/default.nix {inherit lib;};
  "unit/docker/stacks/bifrost/docker/bifrost/config" = import ./unit/docker/stacks/bifrost/docker/bifrost/config.nix {inherit lib;};
  "unit/modules/software/basalt" = import ./unit/modules/software/basalt.nix {inherit lib;};
  "unit/modules/software/bifrost" = import ./unit/modules/software/bifrost.nix {inherit lib;};
  "integration/gateway" = import ./integration/gateway.nix {inherit lib;};
  structure = import ./repository/structure.nix {inherit lib;};
}
// lib.optionalAttrs (evaluationSystem == null || self.nixosConfigurations.rwslaptop.pkgs.stdenv.hostPlatform.system == evaluationSystem) {
  displaylink = import ./unit/modules/software/displaylink.nix {inherit self;};
}
// lib.optionalAttrs (evaluationSystem == null || self.nixosConfigurations.gayming.pkgs.stdenv.hostPlatform.system == evaluationSystem) {
  securityApparmor = import ./security-apparmor.nix {inherit lib self;};
  security = import ./security.nix {inherit lib self includeSystemEvaluation;};
  securityImpermanence = import ./security-impermanence.nix {inherit lib self;};
  securityNix = import ./unit/modules/config/security/nix.nix {inherit lib self;};
}
