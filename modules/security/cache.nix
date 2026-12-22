let
  policy = cuda: {lib, ...}: {
    nix.settings = {
      require-sigs = lib.mkForce true;
      trusted-users = lib.mkForce ["root"];
      trusted-substituters = lib.mkForce [];
      substituters = lib.mkForce (
        [
          "https://cache.nixos.org"
          "https://nix-community.cachix.org"
        ]
        ++ lib.optional cuda "https://cache.nixos-cuda.org"
      );
      trusted-public-keys = lib.mkForce (
        [
          "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
          "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
        ]
        ++ lib.optional cuda "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M="
      );
    };
  };
in
  _: {
    repository.features = [
      {
        nixos = {
          targets = ["gayming"];
          module = policy true;
        };
      }
      {
        nixos = {
          targets = ["rwslaptop"];
          module = policy false;
        };
        darwin = {
          targets = ["studio"];
          module = policy false;
        };
      }
    ];
  }
