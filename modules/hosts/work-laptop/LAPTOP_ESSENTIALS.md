# Check the laptop after installation

1. Test the brightness, media, battery, lock, and power profile controls in Caelestia.
2. Check that `fwupd` is enabled.
3. Run `fwupdmgr get-updates`. Repeat this check before each firmware change.
4. Run `hyprctl monitors` before you configure the internal display, external displays, or dock.

## Select hardware services

| Condition | Action |
| --- | --- |
| You use Thunderbolt devices. | Enable `bolt`. |
| The fingerprint reader passes the `fprintd-enroll` test. | Keep `fprintd` enabled. |
| The Intel hardware supports `thermald`. | Enable `thermald`. |
| The generated configuration or a test shows a hardware problem. | Apply the necessary GPU, Wi-Fi, webcam, audio, or suspend correction. |

## Set up work software

Register each vendor archive in the Nix store before you rebuild with that feature enabled.
Use the applicable procedure to change [the laptop configuration](default.nix).

| Procedure | Setting |
| --- | --- |
| [Citrix Workspace](../../../NIXOS_INSTALLATION.md#citrix-workspace) | `myConfig.citrix.enable` |
| [DisplayLink](../../../NIXOS_INSTALLATION.md#displaylink) | `myConfig.displaylink.enable` |

Test DisplayLink with your dock.
At boot, the laptop starts `dlm` and loads the `evdi` kernel module.
The configuration enables the `displaylink` and `modesetting` drivers.
Use a render device override only if the dock test shows a need.
