# Post-quantum network unlock for gayming

**Recommendation, 25 December 2026.** Rehearse upstream Clevis
`tang-pqc` with Tang on Unraid before using it on a real disk. It fits the
existing Docker server and NixOS early-boot design without introducing a
key escrow service. If post-quantum protection is required now, keep the
independent console passphrase and defer unattended enrollment until the
hybrid path passes the tests below. This is a research note. The current
[migration](../migration/README.md) still uses classical Tang.

## What changed upstream

[Classical Tang](https://github.com/latchset/tang#tang-protocol) relies on
ECDH for the binding itself. Putting a post-quantum tunnel in front of it
leaves that binding unchanged. The new [Clevis pin](https://github.com/latchset/clevis/pull/583)
combines ECMR and ML-KEM-768 by default and uses a separate KEM recovery
channel. This is a hybrid key exchange. The [server design](https://github.com/latchset/tang/pull/165)
still signs advertisements with its signing key. Do not assume post-quantum
authentication, client identity checks or protection from someone who can
reach Tang with the disk. Retain the [LAN restrictions](../migration/README.md#stage-tang-on-unraid).

| Component | gayming lock | Release to evaluate |
| --- | --- | --- |
| Clevis | 24 | [26](https://github.com/latchset/clevis/releases/tag/v26) adds the separate `tang-pqc` pin |
| Tang | 15 | [17](https://github.com/latchset/tang/releases/tag/v17) adds hybrid recovery |
| jose | 14 | [16](https://github.com/latchset/jose/releases/tag/v16) adds ML-KEM support |
| OpenSSL | 3.5.9 | [Clevis requires 3.5+](https://github.com/latchset/clevis#pin-tang-pqc-hybrid-eccml-kem) with ML-KEM and HKDF support |

Versions were evaluated from [flake.lock](../flake.lock) in the repository root.
Recheck after updating the lock with

```sh
nix eval --offline --impure --json --expr '
  let p = (builtins.getFlake (toString ./.)).nixosConfigurations.gayming.pkgs;
  in [ p.clevis.version p.tang.version p.jose.version p.openssl.version ]'
```

## Acceptance tests before deployment

1. Build the [Docker image](../migration/tang-image.nix), recovery media and
   [initrd](../migration/unlock.nix) against a consistent package set.
   The [pinned askpass module](https://github.com/NixOS/nixpkgs/blob/478c8314389ef60a6286b825d8ab363ab62f73bd/nixos/modules/system/boot/clevis-luks-askpass.nix)
   includes the configured Clevis package and separately includes
   `pkgs.jose`. Its `useTang` flag orders startup after networking. It does
   not choose the pin. [Force the Clevis build](https://github.com/latchset/clevis#pin-tang-pqc-hybrid-eccml-kem)
   with `-Dtang-pqc=enabled` and verify both hybrid helpers are present.
2. Check that the running container serves a signed `/adv-kem` and completes
   hybrid recovery. [Tang can build without KEM support](https://github.com/latchset/tang/pull/165)
   and still serve classical requests. Verify persistence of the EC and KEM
   keys across container recreation and an Unraid restart.
3. Extend the [two-VM rehearsal](../migration/test.nix) on disposable LUKS2
   media. Verify the trusted server identity out of band and require an
   incorrect identity to fail enrollment. Confirm the token names
   `tang-pqc`. Boot with only that automatic slot plus a tested manual
   passphrase. Check unattended unlock, then block KEM recovery while leaving
   classical Tang reachable and require manual entry. Repeat with no network.
4. A server upgrade preserves old clients. An existing `tang` slot remains
   an independent classical unlock path. Plan a separate enrollment and
   retirement step after verifying hybrid boot and offline recovery. Keep
   backups of older headers private and account for their older slots.
   See [Clevis LUKS binding](https://github.com/latchset/clevis/blob/master/src/luks/clevis-luks-bind.1.adoc)
   and [Tang compatibility](https://github.com/latchset/tang/pull/165).

## Other options

- [luksrku](https://github.com/johndoe31415/luksrku) automates root unlock
  with a 256-bit pre-shared secret and TLS 1.3. Its documented groups are
  X448 and X25519. The server holds the LUKS passphrases and the client
  needs its secret at boot. This changes the trust and backup requirements
  and provides no documented ML-KEM exchange.
- [OpenSSH](https://www.openssh.org/pq.html) offers hybrid key exchange,
  including ML-KEM with X25519. Manual SSH unlock needs an operator.
  Automating delivery would require a credential and key-release policy,
  and SSH key exchange alone does not provide Tang's binding service.

The hybrid builds, trust checks and boot scenarios above remain unverified
in this repository. The existing classical VM test cannot establish them.
