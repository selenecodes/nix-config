{forHosts}:
forHosts "all" ({
  host,
  config,
  home,
  ...
}: {
  # This test tests invalid account names to ensure secrets cannot be assigned to a blank login.
  testPrimaryUserRejectsEmptyOrWhitespaceNames = {
    expr = map host.options.myConfig.user.name.type.check ["" " " "alex"];
    expected = [false false true];
  };
  # This test tests primary account selection to ensure Home Manager and system users agree on the home directory.
  testPrimaryUserOwnsManagedHome = {
    expr = home.home.homeDirectory;
    expected = config.users.users.${config.myConfig.user.name}.home;
  };
})
