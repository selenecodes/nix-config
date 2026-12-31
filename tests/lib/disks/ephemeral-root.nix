_: {
  # This test tests empty disk selection to ensure formatting requires an explicit target.
  testLayoutNeedsAnExplicitDisk = {
    expr = import ../../../lib/disks/ephemeral-root.nix {device = "";};
    expectedError.type = "AssertionError";
  };
}
