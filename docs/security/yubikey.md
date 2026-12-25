# Hardware keys for SSH, sudo and login

Everything here is off until you enroll a key and turn it on. Always enroll two keys, one to use and one to keep somewhere safe as a backup. Set a FIDO2 PIN on both first:

```sh
ykman fido access change-pin
```

This page does not change disk encryption or Git signing. Commits are still signed through 1Password.

## SSH to gayming

1. On the computer you connect from, plug in the first key and create an SSH key on it. Repeat with the backup key and another file name.

   ```sh
   ssh-keygen -t ed25519-sk -O verify-required -C primary -f ~/.ssh/gayming-primary
   ```

   The SSH that comes with macOS may not support hardware keys. If this fails on the Studio, run `nix shell nixpkgs#openssh` first. You need that version to connect as well.

2. Add both `.pub` lines to the gayming configuration. Public keys are safe to publish.

   ```nix
   myConfig.security.ssh = {
     hardwareKeys = [
       "sk-ssh-ed25519@openssh.com AAAA... primary"
       "sk-ssh-ed25519@openssh.com AAAA... backup"
     ];
     # Ask for the PIN as well as a touch.
     verifyHardwareKeys = true;
   };
   ```

3. Switch, then test each key. `IdentitiesOnly` stops 1Password from offering the existing key.

   ```sh
   ssh -o IdentitiesOnly=yes -o IdentityAgent=none -i ~/.ssh/gayming-primary selene@gayming
   ```

4. When both work, you can set `requireHardwareKey = true`. gayming then refuses the existing key, so 1Password can no longer log in there. Keep a session open while you switch, and test both keys in a new one.

## sudo, login and lock screen

The rules go in `myConfig.security.yubikey.pam` on each Linux host.

| Service | Covers |
| --- | --- |
| `sudo` | `sudo` in a terminal |
| `polkit` | Password dialogs on the desktop |
| `login` | The greeter and text consoles |
| `lockscreen` | The Caelestia lock screen |

`control = "sufficient"` is the default. A touch replaces the password, and the password keeps working without the key. `"required"` needs both, and refuses to build with fewer than two keys.

1. Enroll each key. The name must be `pam://nix-config`. Add `-N` to ask for the PIN too.

   ```sh
   pamu2fcfg -n -o pam://nix-config -i pam://nix-config
   ```

2. Copy each result without the `:` at the start. The same values work on both hosts.

   ```nix
   myConfig.security.yubikey.pam = {
     services = ["sudo"];
     credentials = [
       "keyHandle,publicKey,es256,+presence"
       "keyHandle,publicKey,es256,+presence"
     ];
   };
   ```

   These values cannot log in without the physical key, but this repository is public. Anyone can see that you use these keys, and anyone who has the key itself can test that it belongs here.

3. Open a second terminal and run `sudo -s`. Leave that root shell open.

4. Switch. In the first terminal, run `sudo -k true` with the primary key, with the backup key, and with no key.

5. Start with `sudo`. Add the other services one at a time, and test each before you add the next.

Good to know:

- While a key is plugged in, the prompt waits for a touch before it asks for the password.
- After a login with only a touch, GNOME Keyring stays locked, because it opens with the password. It asks for the password when an app needs it.
- On the lock screen, press Enter with an empty password and then touch the key.

## Recovery

- **You lost one key.** Use the other one. Remove the lost key from the configuration, switch, and enroll a replacement.
- **sudo fails.** Go back in the open root shell with `nixos-rebuild switch --rollback`.
- **You cannot log in.** Choose an older generation in the boot menu. The laptop keeps only two, so do not switch again before you have tested a change.
- **The lock screen does not accept anything.** Press Ctrl+Alt+F3, log in there, and run `loginctl unlock-session` with the number from `loginctl`.
- **SSH refuses you.** Log in at gayming itself. SSH settings do not affect the console.
