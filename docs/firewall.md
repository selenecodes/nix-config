# Firewall

Both NixOS hosts refuse every incoming connection that is not in this table.

| Service | This host | Its containers | Home network | Tailnet | Other networks |
|---|---|---|---|---|---|
| SSH on gayming (22) | yes | no | IPv4 only | yes | no |
| Basalt on gayming (8000) | yes | yes, except on the default Docker network | IPv4 only | no | no |
| DNS for rootful Podman networks (53) | yes | yes | no | no | no |
| Bifrost (4000) | yes | no | no | no | no |
| Other published container ports, such as databases | yes | yes | no | no | no |
| Anything on the laptop | yes | no | no | no | no |

Ping works from everywhere, and so does the ICMPv6 that IPv6 needs. Tailscale needs no open
port. Steam, Bluetooth, the desktop and Wake-on-LAN open none either; the network card itself
handles Wake-on-LAN.

- "Home network" is the range in `lib/ai/topology.nix`. Another network that uses the same range
  counts as home.
- Home rules are for IPv4 only, on purpose. The home IPv6 range comes from the provider and can
  change. Rules for an interface, such as `tailscale0`, cover IPv4 and IPv6.
- `tests/security-firewall.nix` fails when a module opens something new. If that is what you want,
  update the test and this table together.

## Containers

Docker forwards published ports past the normal firewall, so `docker run -p 5432:5432 postgres`
used to be open to every network the host was on. `modules/config/security/firewall.nix` now
refuses that. Only the host and its containers can reach a published port.

To reach a development server from another device at home or on the tailnet:

```nix
myConfig.security.firewall.containers.reachablePublishedPorts = [3000];
```

To go back to Docker's own behaviour, set `blockPublishedPorts = false` in the same place.

Rootless Podman publishes ports with ordinary sockets, which the normal firewall already refuses.

### Keep containers off private networks

This is off by default:

```nix
myConfig.security.firewall.containers = {
  blockPrivateNetworks = true;
  # Basalt on gayming is always allowed. Add others here.
  allowedPrivateDestinations = [
    {
      address = "192.0.2.10";
      port = 443;
    }
  ];
};
```

Containers then reach the Internet, DNS servers and each other, but not the home network, the
tailnet or a VPN. Turn it on only if the addresses Bifrost uses at work (Azure and GitLab) are
public. If they are private, for example over the VPN, Bifrost cannot reach them until you add them.

It does not cover:

- rootless Podman and `--network=host`, whose traffic looks like that of any other program;
- devices at home that a container reaches by a public IPv6 address. Docker networks have no IPv6
  unless you turn it on;
- Docker networks with a custom bridge name. The rules look for `docker0`, `br-*` and `podman*`.

### When something is refused

```sh
journalctl -k --grep 'refused'
```

At most ten lines per minute are logged for each kind.

## Example Tailscale policy

**This is an example. Nothing in this repository reads it or changes your tailnet.** The
firewall above still applies, whatever the tailnet policy allows.

A new tailnet lets every device reach every other device on all ports. This example only lets
your own devices use SSH on each other. Before you use it, compare it with your current policy in
the [admin console](https://login.tailscale.com/admin/acls): saving it replaces everything that
is there, including rules for shared devices, exit nodes and subnet routes.

```jsonc
{
  "grants": [
    // SSH between devices of the same user. Everything not listed is refused, databases too.
    {
      "src": ["autogroup:member"],
      "dst": ["autogroup:self"],
      "ip": ["tcp:22"]
    }
    // Only if you use an exit node:
    // , {"src": ["autogroup:member"], "dst": ["autogroup:internet"], "ip": ["*"]}
  ],

  // Tailscale refuses to save the policy when a test fails.
  // Replace the user, and the address with gayming's (`tailscale ip -4`).
  "tests": [
    {
      "src": "you@example.com",
      "accept": ["100.64.0.10:22"],
      "deny": ["100.64.0.10:5432", "100.64.0.10:8000"]
    }
  ]
}
```

Keep a session at the machine itself, or on the home network, open while you change it.

See [grants](https://tailscale.com/docs/features/access-control/grants/grants-explained) and the
[policy file syntax](https://tailscale.com/docs/reference/syntax/policy-file).
