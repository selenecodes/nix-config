{
  forHosts,
  lib,
}:
forHosts "all" ({
  homeContribution,
  pkgs,
  hasPackage,
  ...
}: {
  # This test tests cluster tooling to ensure local testing and chart deployment share one profile.
  testHomeIncludesClusterTools = {
    expr = lib.all (p: hasPackage p (homeContribution.home.packages or [])) (with pkgs; [kubectl kubectx kubernetes-helm kind tilt ctlptl]);
    expected = true;
  };
})
