{
  lib,
  self,
  includeSystemEvaluation ? true,
  evaluationSystem ? null,
}: let
  # Hosts that the current system can evaluate.
  nativeHosts =
    lib.filterAttrs (_: host:
      evaluationSystem == null || host.pkgs.stdenv.hostPlatform.system == evaluationSystem);
in
  {
    featureTargeting = import ./unit/modules/framework/modules.nix {inherit lib;};
    "unit/lib/ai/lib" = import ./unit/lib/ai/lib.nix {inherit lib;};
    "unit/lib/ai/default" = import ./unit/lib/ai/default.nix {inherit lib;};
    "unit/docker/stacks/bifrost/docker/bifrost/config" = import ./unit/docker/stacks/bifrost/docker/bifrost/config.nix {inherit lib;};
    "unit/modules/software/basalt" = import ./unit/modules/software/basalt.nix {inherit lib self nativeHosts;};
    "unit/modules/software/bifrost" = import ./unit/modules/software/bifrost.nix {inherit lib self nativeHosts;};
    "integration/gateway" = import ./integration/gateway.nix {inherit lib;};
    "unit/modules/config/security/apparmor" = import ./unit/modules/config/security/apparmor.nix {inherit lib self nativeHosts;};
    "unit/modules/software/docker" = import ./unit/modules/software/docker.nix {inherit lib self nativeHosts;};
    "integration/ephemeral-root" = import ./integration/ephemeral-root.nix {inherit lib self nativeHosts;};
    "unit/modules/config/security/impermanence" = import ./unit/modules/config/security/impermanence.nix {inherit lib self nativeHosts;};
    "unit/lib/disks/ephemeral-root" = import ./unit/lib/disks/ephemeral-root.nix {inherit lib self nativeHosts;};
    "unit/lib/disks/ephemeral-root-mounts" = import ./unit/lib/disks/ephemeral-root-mounts.nix {inherit lib self nativeHosts;};
    "unit/modules/config/security/nix-mineral" = import ./unit/modules/config/security/nix-mineral.nix {inherit lib self nativeHosts includeSystemEvaluation;};
    "unit/modules/hosts/gayming/boot" = import ./unit/modules/hosts/gayming/boot.nix {inherit lib self nativeHosts;};
    "unit/modules/software/openssh" = import ./unit/modules/software/openssh.nix {inherit lib self nativeHosts;};
    "integration/open-ports" = import ./integration/open-ports.nix {inherit lib self nativeHosts;};
    "unit/modules/config/base/default" = import ./unit/modules/config/base/default.nix {inherit lib self nativeHosts;};
    "unit/modules/framework/nixos" = import ./unit/modules/framework/nixos.nix {inherit lib self nativeHosts includeSystemEvaluation;};
    "unit/modules/framework/darwin" = import ./unit/modules/framework/darwin.nix {inherit lib self nativeHosts includeSystemEvaluation;};
    "unit/modules/software/neovim" = import ./unit/modules/software/neovim.nix {inherit lib self nativeHosts;};
    "unit/modules/software/zed" = import ./unit/modules/software/zed.nix {inherit lib self nativeHosts;};
    "unit/modules/software/zsh" = import ./unit/modules/software/zsh.nix {inherit lib self nativeHosts;};
    "unit/modules/software/hyprland-caelestia/caelestia" = import ./unit/modules/software/hyprland-caelestia/caelestia.nix {inherit lib self nativeHosts;};
    "integration/caches" = import ./integration/caches.nix {inherit lib self nativeHosts;};
    "integration/startup" = import ./integration/startup.nix {inherit lib self nativeHosts;};
    "repository/outputs" = import ./repository/outputs.nix {inherit lib self;};
    structure = import ./repository/structure.nix {inherit lib;};
  }
  // lib.optionalAttrs (evaluationSystem == null || self.nixosConfigurations.rwslaptop.pkgs.stdenv.hostPlatform.system == evaluationSystem) {
    displaylink = import ./unit/modules/software/displaylink.nix {inherit self;};
  }
  // lib.optionalAttrs (evaluationSystem == null || self.nixosConfigurations.gayming.pkgs.stdenv.hostPlatform.system == evaluationSystem) {
    securityNix = import ./unit/modules/config/security/nix.nix {inherit lib self;};
  }
