# Host security

Run `just security-inventory` before changing host policy. The inventory assigns
a read-only profile to each flake output. The configuration tests compare the
complete set of output names and platforms. Add new hosts there first. Profiles
describe intended policy and do not certify the state of a running machine.

| Boundary | Threat | Control and evidence |
| --- | --- | --- |
| Source to activation | Upstream substitution or a changed checkout | Review immutable inputs, trusted cache keys and the exact deployment commit |
| Network to desktop | Impersonation or stolen software keys | Compare host fingerprints at the console, enroll independent hardware keys and test rejection |
| Laptop in transit | Theft or untrusted peripherals | Verify disk encryption and recovery before later boot and USB changes |
| Desktop workloads | Privileged daemon or GPU access | Track Docker and input group access separately from sudo |
| Recovery | Lost token or failed rebuild | Keep an offline spare, independent disk recovery and a known-good generation |

The strict laptop profile needs work-device approval for firmware changes and
must preserve docking. The desktop needs GPU and controller tests. Studio uses
Apple's own boot and login controls. Keep machine SOPS identities for unattended
services separate from human signing keys. A compromised administrator or
already-running process can change local policy. Protect the independent
recovery media and review repository changes from a trusted device.

For exceptions record the host, affected control, reason, owner, expiry and
removal test in the change review. Never publish private key handles, PINs,
hardware serial numbers, recovery codes or SOPS identities in this public repo.

## Source and cache review

Run `just security-pins` after updating inputs. Review the upstream owner and
diff even when the new hash is valid. The check covers flake revisions and NAR
hashes, literal Dockerfile FROM lines and line-oriented workflow uses entries.
It does not parse arbitrary YAML or Nix expressions. Local Compose build tags,
Homebrew, live Bifrost data, apt repositories and upstream Basalt builds need
separate review. Do not treat these builds as fully reproducible.

Only root is a trusted daemon user. Check remote builders and non-root cache
workflows before switching. Keep the CUDA cache limited to gayming. Review
`nix config show` after activation for effective settings and extra overrides.

See [enrollment and recovery](enrollment.md) before enabling hardware policies.
