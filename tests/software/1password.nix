{
  forHosts,
  lib,
}:
forHosts "all" ({
  config,
  home,
  ...
}: {
  # This test tests credential integration to ensure SSH clients can use the native agent.
  testOnePasswordProvidesPlatformAgent = {
    expr = config.programs._1password.enable && lib.hasInfix "agent.sock" home.myConfig.ssh.identityAgent;
    expected = true;
  };
})
