{
  forHosts,
  lib,
}:
forHosts "all" ({
  host,
  home,
  darwin,
  ...
}: let
  options = (host.options.home-manager.users.type.getSubOptions []).myConfig.git.signing;
  signingWith = key:
    (host.extendModules {
      modules = [
        {
          home-manager.users.selene.myConfig.git.signing = {
            key = lib.mkForce key;
            sshSignProgram = lib.mkForce "/usr/bin/ssh-keygen";
          };
        }
      ];
    }).config.home-manager.users.selene.programs.git.signing;
in {
  # This test tests signing defaults to ensure Git needs no secrets in a fresh profile.
  testGitDefaultsToNoKeyAndNoExternalSigner = {
    expr = [options.key.default options.sshSignProgram.default (options.key.type.check false)];
    expected = [null null false];
  };
  # This test tests credential storage to ensure Git delegates secrets to the native keyring.
  testGitUsesPlatformCredentialStore = {
    expr = home.programs.git.settings.credential.credentialStore;
    expected =
      if darwin
      then "keychain"
      else "secretservice";
  };
  # This test tests signing overrides to ensure users can replace both the key and the signer.
  testGitHonorsExplicitSshKeyAndSigner = {
    expr = lib.getAttrs ["format" "key" "signer" "signByDefault"] (signingWith "~/.ssh/id_ed25519.pub");
    expected = {
      format = "ssh";
      key = "~/.ssh/id_ed25519.pub";
      signer = "/usr/bin/ssh-keygen";
      signByDefault = true;
    };
  };
  # This test tests a cleared signing key to ensure a leftover signer cannot force signing.
  testNullGitKeyDisablesAutomaticSigning = {
    expr = (signingWith null).signByDefault;
    expected = null;
  };
})
