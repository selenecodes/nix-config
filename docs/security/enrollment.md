# Enroll and recover hardware keys

Use a trusted console with FIDO-enabled OpenSSH, a FIDO2 PIN and a token
supporting resident Ed25519 credentials. On Studio check the selected
ssh-keygen build for hardware support. Keep the existing 1Password agent
and a working console session until you have tested a spare independently.

1. Insert only the primary device. Confirm its identity locally. Set the FIDO2
   PIN interactively with the manufacturer's tool if needed. Never reset a
   token as part of enrollment.
2. Run `just yubikey-enroll ssh primary` and `just yubikey-enroll git primary`.
   Confirm the PIN and touch requests. The recipes sign a local challenge
   and verify it against the matching public credential without an agent.
3. Remove it. Repeat with a different token using `spare`, then optionally
   `recovery`. Use the same slot name on each machine for a given device.
   Distinct public keys alone do not prove separate hardware.
4. Run `just yubikey-verify ssh spare` and `just yubikey-verify git spare`.
   Compare the fingerprints with the enrolled records. Only copy the first
   two fields of each .pub file into reviewed public inventories.
5. Keep the backup off-site. Preserve the LUKS recovery passphrase, FileVault
   recovery key, SOPS recovery and 1Password Emergency Kit independently.

## Moving to another host

Transfer only the relevant encrypted handle files and public counterparts
under ~/.ssh/nix-hardware via trusted offline media with directory mode 0700
and file mode 0600. Alternatively recover resident credentials using
`ssh-keygen -K` in an empty private directory, check each public fingerprint
against your records, then move the matching pairs to the expected filenames.
This can retrieve other resident SSH credentials too. Protect all output.
Repeat the challenge tests before relying on the new host.

## Lost device

Use the spare at a trusted console. Remove the lost public credentials from
SSH, Git deployment trust, external accounts and any separate recovery lists.
Rebuild all relying hosts, verify the old credential is absent and enroll a
replacement. Recheck hardware access before ending the console session.
For a failed activation select the previous generation locally and restore
access before retrying. These recipes never change PAM, disk slots or PINs.
