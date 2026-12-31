{
  lib,
  hosts,
}:
lib.mapAttrs (_: host: let
  signingWith = settings:
    lib.getAttrs ["format" "key" "signer" "signByDefault"]
    (host.extendModules {
      modules = [{home-manager.users.selene.myConfig.git.signing = lib.mapAttrs (_: lib.mkForce) settings;}];
    }).config.home-manager.users.selene.programs.git.signing;
in {
  testSigningUsesTheGivenKeyAndProgram = {
    expr = signingWith {
      key = "~/.ssh/other.pub";
      sshSignProgram = "/usr/bin/ssh-keygen";
    };
    expected = {
      format = "ssh";
      key = "~/.ssh/other.pub";
      signer = "/usr/bin/ssh-keygen";
      signByDefault = true;
    };
  };
  # A program that is left behind must not make Git sign without a key.
  testNoKeyMeansNoSigning = {
    expr = lib.getAttrs ["key" "signByDefault"] (signingWith {
      key = null;
      sshSignProgram = "/usr/bin/ssh-keygen";
    });
    expected = {
      key = null;
      signByDefault = null;
    };
  };
})
hosts
