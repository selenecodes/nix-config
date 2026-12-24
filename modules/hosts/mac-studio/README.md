# Mac Studio (`studio`)

`modules/config/security/darwin.nix` sets the firewall, `sudo`, updates and
privacy. macOS only lets you change the settings below yourself. Activation warns
about FileVault, Gatekeeper and the screen lock, but never changes them.

## FileVault

The disk is already encrypted, but without FileVault it opens without your password.

1. Open System Settings > Privacy & Security > FileVault and choose **Turn On**.
2. Save the recovery key in 1Password and somewhere else, not only on this Mac.
   Without the password and the key, your files are gone.
3. Check it with `fdesetup status`.

After a restart, someone has to type the password before the network, Docker and
Bifrost start. To undo it, choose **Turn Off** in the same place.

## Screen lock

Open System Settings > Lock Screen. Set "Require password after screen saver
begins or display is turned off" to **Immediately** or **After 5 seconds**.

## Safari

Open Safari > Settings > General and turn off "Open safe files after downloading".
Nix does not set this, because the terminal would need access to Safari's data.

## Security updates

Open System Settings > Privacy & Security > Background Security Improvements and
check that **Automatically Install** is on.

## Remote access

Open System Settings > General > Sharing. Turn off Remote Login (SSH), Remote
Management, Screen Sharing and Remote Apple Events if you don't use them. To keep
SSH off from Nix, set `services.openssh.enable = false` for `studio`. That also
ends open SSH sessions, so run it on the Mac itself.

## Touch ID for sudo

This needs a Magic Keyboard with Touch ID, or an Apple Watch that is turned on in
System Settings > Touch ID & Password. The password always keeps working.

## Undo

Removing `darwin.nix` does not reset the firewall, update or privacy settings, only
`sudo`. Change them in System Settings, or turn off the firewall with:

```bash
sudo /usr/libexec/ApplicationFirewall/socketfilterfw --setglobalstate off
```
