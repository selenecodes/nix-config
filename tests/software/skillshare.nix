{
  forHosts,
  self,
}:
forHosts "all" ({
  homeContribution,
  pkgs,
  hasPackage,
  ...
}: {
  # This test tests skillshare package selection to ensure the CLI comes from the pinned flake
  # input.
  testInstallsSkillshareForPrimaryUser = {
    expr = hasPackage self.inputs.skillshare.packages.${pkgs.stdenv.hostPlatform.system}.default (homeContribution.home.packages or []);
    expected = true;
  };
})
