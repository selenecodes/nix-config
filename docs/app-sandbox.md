# App sandbox

Signal, Slack and Obsidian can run in a sandbox made with
[NixPak](https://github.com/nixpak/nixpak), which uses bubblewrap. Each one has a
switch and is off by default, because it has not been tried on a real desktop yet.

```nix
# In modules/hosts/<host>/default.nix
myConfig.security.appSandbox = {
  signal.enable = true;
  slack.enable = true;
  obsidian = {
    enable = true;
    vaults = ["/full/path/to/vault"];
  };
};
```

## Turning one on

1. For Signal, run `grep safeStorageBackend ~/.config/Signal/config.json`. If it
   shows a keyring such as `gnome_libsecret`, leave the sandbox off: Signal cannot
   reach the keyring in there and will show a database error. If that happens, do not
   let it delete data; switch the sandbox off again.
2. Quit the app completely, also from the tray. Two copies must not use the same data.
3. Remove old entries for the app from `~/.config/autostart`. They can start the app
   without the sandbox. "Start at login" inside the app does not work in the sandbox.
4. Rebuild, log out and back in, then start the app.

To go back, quit the app, switch it off and rebuild. The app keeps using its own
folder in `~/.config`, so its data does not move.

## What an app can reach

- Its own folder in `~/.config`, `~/Downloads`, and for Obsidian the listed vaults.
- Other files only when you pick them in the file picker. Dragging or pasting a file
  from another folder does not work.
- The network, including services on this computer such as `localhost`.
- The screen, graphics card, notifications and tray. Signal and Slack also get sound
  and webcams that were connected before they started.

Anything an app saves elsewhere ends up in `~/.local/share/app-sandbox/<app ID>`.
SSH and GPG keys, other apps' data, the keyring, `/run/secrets` and the Docker socket
are not there. The Obsidian Git plugin therefore cannot use SSH keys.

A Wayland app may still be able to read the screen or clipboard, because Hyprland gives
every app the same access. Variables in the terminal you start an app from are also
passed on.

## Apps without a sandbox

- **Browsers** isolate every site themselves, and more strictly than this would. They
  also need password managers, security keys and files from many places.
- **Steam** already uses its own containers and needs many devices and game folders.
- **Zed and Claude Desktop** need your projects, tools and Git credentials to be useful.
- **Citrix** needs X11 and its own background services.
