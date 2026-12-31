{
  forHosts,
  lib,
}:
forHosts "all" ({
  config,
  home,
  ...
}: {
  # This test tests credential integration to ensure Git and SSH can use the native agent.
  testOnePasswordProvidesPlatformAgentAndSigner = {
    expr = config.programs._1password.enable && lib.hasSuffix "op-ssh-sign" home.myConfig.git.signing.sshSignProgram && lib.hasInfix "agent.sock" home.myConfig.ssh.identityAgent;
    expected = true;
  };
})
