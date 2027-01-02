# USB and Thunderbolt devices

## USBGuard

USBGuard blocks a USB device that is not on the host's list when you plug it in. It is off by default,
because the list has to come from the real devices.

### Turn it on

1. Connect every USB device you use on that host: keyboard, mouse, receivers, Bluetooth adapter,
   docks with everything on them, and both YubiKeys. One run only sees what is connected then, so run
   it again for the rest and add the new lines.
2. Run `just usbguard-rules` and read the result. Remove what you do not recognise.
3. Store the rules. This repository is public, and the full rules contain serial numbers.

   **In sops (recommended).** `.sops.yaml` already has a rule for these files:

   ```sh
   file=secrets/usbguard-rwslaptop.json # or usbguard-gayming.json
   just usbguard-rules | nix run nixpkgs#sops -- encrypt --input-type binary --output-type json --filename-override "$file" /dev/stdin > "$file"
   nix run nixpkgs#sops -- edit --input-type binary --output-type binary "$file" # read or change it
   git add "$file"
   ```

   Then in the host's `default.nix` (add `config` to its arguments):

   ```nix
   sops.secrets.usbguard-rules = {
     sopsFile = ../../../secrets/usbguard-rwslaptop.json;
     format = "binary";
     restartUnits = ["usbguard.service"];
   };
   myConfig.security.usbguard = {
     enable = true;
     rulesFile = config.sops.secrets.usbguard-rules.path;
   };
   ```

   **In the repository, as hashes.** `just usbguard-rules --hash-only` prints rules without names or serial
   numbers. Put them in `myConfig.security.usbguard.rules`. The hash is made from the serial number
   too, without a secret key. Someone who knows the model and how its serial numbers look could try
   them all. A hash also shows whether two hosts use the same device.
4. Check first that another way in works: the laptop's own keyboard, or SSH to `gayming`.
5. Run `just build <host>`, then unplug and reconnect each device, one at a time. Do the keyboard last.

### What a rule checks

The vendor and product number alone are easy to fake: any programmable USB stick can claim to be your
keyboard. The hash covers those numbers, the name, the serial number and the full description of the
device, including its interfaces. A keyboard hidden in a USB stick therefore does not match. The rules
also spell out the name, serial number and interfaces, so you can see what you allow.

This recognises a device, it does not prove what it is. Someone who had your device in their hands can
copy all of it. Devices without a serial number, often receivers and YubiKeys, match every device of
the same model and version. You can limit those to one port with the `via-port` that the generator
suggests. Do that only for a device that never moves and is not on a dock: port numbers can change
after a reboot, and then the device is blocked.

### What to expect

- Devices that are connected at boot keep working, listed or not. The disk password prompt is not
  affected either, because USBGuard starts later. So someone who can reboot the computer with their
  device connected gets past USBGuard.
- A device that shows up just after USBGuard starts, or that reconnects after suspend, needs a rule.
- New firmware or another device mode, such as gamepad mode on a keyboard, changes the hash. The same
  goes for a USB 3 device in a USB 2 port. Each variant needs its own rule.
- During a firmware update a device can briefly appear as another device. Run
  `sudo systemctl stop usbguard` before `just firmware-update`, and start it again and update the rules
  afterwards.
- With missing or broken rules USBGuard does not start, and all USB devices work.
  `systemctl --failed` then lists it.

### Allow a blocked device

A notification shows the blocked device. Its Allow button does not work: only root can allow a device.

```sh
usbguard list-devices --blocked
sudo usbguard allow-device <number> # until you unplug it
```

To keep it, add its rule and rebuild, then reconnect the device.

### Roll back

`sudo systemctl stop usbguard` allows new devices again; devices that are already blocked need to be
reconnected. If the keyboard is blocked, use SSH or the laptop's own keyboard. Otherwise reboot and
choose the generation from before USBGuard in the boot menu, which runs before Linux.
Set `enable = false` to turn it off for good.

## Thunderbolt

Some Thunderbolt devices use PCIe, which can read and write memory directly. With `user` or `secure`
security in the firmware, Linux keeps PCIe off on a new device until something approves it. Screens and
USB on a dock work without approval.

`bolt` approves devices and remembers them. It is off. It helps when a part of the dock that uses PCIe,
such as its network port, does not work. Check the laptop first:

```sh
cat /sys/bus/thunderbolt/devices/domain*/{security,iommu_dma_protection}
```

- `user` or `secure`, and `0`: a new device waits until you run `boltctl enroll <uuid>`. After that it
  connects by itself.
- `user` or `secure`, and `1`: `bolt` approves every new device **without asking**, and has no setting to
  ask anyway. The device only reaches memory that its driver gave it, but without `bolt` its PCIe would
  stay off.
- `none`: the firmware already connects everything, so `bolt` does not add protection.

To turn it on, add this to the laptop's `default.nix`:

```nix
services.hardware.bolt.enable = true;
```
