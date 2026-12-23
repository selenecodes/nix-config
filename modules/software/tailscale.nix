_: {
  repository.features = [
    {
      nixos = {
        targets = ["gayming"];
        module = {lib, ...}: {
          services.tailscale.enable = true;
          # Keep the upstream unit's NetworkManager.service ordering. Tailscale
          # follows connection changes and can start before the first DHCP lease.
          systemd.services.tailscaled.after = lib.mkForce ["NetworkManager.service"];
        };
      };
    }
  ];
}
