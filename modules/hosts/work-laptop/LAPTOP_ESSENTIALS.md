# Laptop essentials

Use this checklist after the first NixOS boot. Test the actual laptop and
dock before you add hardware-specific settings.

## Check the laptop

1. Test the brightness, media, battery, lock, and power profile controls in
   Caelestia.
2. Enable `fwupd`. Run `fwupdmgr get-updates` after installation and before
   changing firmware.
3. Run `hyprctl monitors` before configuring the internal display, external
   displays, or dock.

Enable `bolt` if you use Thunderbolt devices. Test the fingerprint reader
with `fprintd-enroll` before keeping `fprintd` enabled. Use `thermald` on
supported Intel hardware. Add GPU, Wi-Fi, webcam, audio, and suspend fixes
when the generated hardware configuration or your tests show a need.

## Set up work software

The settings `myConfig.citrix.enable` and `myConfig.displaylink.enable` in
[`default.nix`](default.nix) control Citrix Workspace and DisplayLink.
Register each vendor download in the Nix store before you rebuild with the
feature enabled. Follow the [Citrix instructions](../../../NIXOS_INSTALLATION.md#citrix-workspace)
and [DisplayLink instructions](../../../NIXOS_INSTALLATION.md#displaylink).

Test DisplayLink with the dock you use. With DisplayLink enabled,
`rwslaptop` starts `dlm` at boot, loads the `evdi` kernel module, and
enables the `displaylink` and `modesetting` drivers. Add a render-device
override only if the test shows you need one.
