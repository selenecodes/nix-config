{forHosts}:
forHosts "all" ({
  name,
  homeContribution,
  ...
}: {
  # This test tests pip configuration targeting to ensure client certificate settings stay off the gaming desktop.
  testOnlyWorkProfilesInstallPipConfig = {
    expr = homeContribution ? home.file.".config/pip/pip.conf";
    expected = name != "gayming";
  };
})
