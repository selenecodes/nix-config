# Security reports and monitoring

All four options start off. Add only the lines you need to the host's NixOS
configuration. The desktop and laptop support the reports and fapolicyd.
Only `gayming` runs an SSH server and offers the CrowdSec option.

```nix
myConfig.security = {
  vulnix.enable = true;
  sbomnix.enable = true;
  fapolicyd.enable = true;
  crowdsec.enable = true; # gayming only
};
```

## Check the running system

The primary user's timers run around noon on Saturday (vulnix) and Sunday
(sbomnix), with up to 30 minutes of random delay. Missed runs catch up when
the user manager starts. Run either service directly after a rebuild.

```sh
systemctl --user start vulnix.service
systemctl --user start sbomnix.service
journalctl --user -u vulnix -u sbomnix
cd "${XDG_STATE_HOME:-$HOME/.local/state}/security-reports"
jq '.[] | {name, affected_by}' vulnix.json
tar -tzf sbom.tar.gz
```

vulnix downloads the NVD feeds. Check each match for backported fixes.
The journal records a package count even when the scan succeeds with findings.
`just security-report --full` still works without these timers.

sbomnix inventories the runtime closure in CycloneDX, SPDX and CSV. It skips
metadata and CPE matching. Neither job uploads reports. Keep the files private
because they list installed software. Each job replaces its last successful
report only after validating the output. Check the journal for the scanned
store path before using an older report.

## Observe program launches

Try fapolicyd on one host first. It monitors execution on selected filesystems
and logs attempts outside the Nix store and system wrappers. Games and locally
built programs can produce many messages. This is a path check. A local user
can put code in the store, and an interpreter can read scripts as data.

```sh
systemctl status fapolicyd
journalctl -u fapolicyd
```

The daemon has privileged access to file events and can slow down launches.
It runs in permissive mode. Stop it with `sudo systemctl stop fapolicyd` if
necessary. The package in `lib/fapolicyd.nix` pins upstream v1.5 by commit and
source hash. Review upstream changes and update both together.

## Observe SSH login attempts

CrowdSec reads the SSH journal in simulation mode. The local API listens on
`127.0.0.1:18080`. The module adds no firewall bouncer, bans or central API
registration. The nixpkgs setup service contacts the CrowdSec Hub to update
its index and install the SSH collection. The flake lock does not pin these
downloads. Leave this option off if you require fully pinned rules.

```sh
systemctl status crowdsec-setup crowdsec
sudo cscli metrics
sudo cscli alerts list
```

To disable an integration, remove its enable line and rebuild. Existing
reports, caches and CrowdSec data remain on disk.
