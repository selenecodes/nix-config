# Virtual machines for isolation

A container shares the host's kernel, so one kernel bug can be enough to break out of it. A virtual machine has its own kernel. This page covers the development VM in this repository, and three other VMs that are not built.

## Development VM

`modules/config/security/isolated-vm.nix` adds a NixOS VM for repositories you do not trust. It is only available on `gayming` and is off by default.

AI agents use the OpenShell sandbox instead, which is set up separately. Use OpenShell to give an agent a task. Use this VM to open, build or run someone else's code yourself.

### Turn it on

Create the shared folder first with `mkdir ~/untrusted`. Then add this to `modules/hosts/gayming/default.nix`:

```nix
myConfig.security.isolatedVm = {
  enable = true;
  projectDirectory = "/home/selene/untrusted";
  authorizedKeys = ["ssh-ed25519 AAAA..."];
};
```

Rebuild, then start the VM and log in:

```sh
sudo systemctl start microvm@dev-vm
ssh dev-vm
```

The first login asks you to confirm a new host key. The shared folder is at `~/project` in the VM. Stop the VM with `sudo systemctl stop microvm@dev-vm`. Its console output is in `journalctl -u microvm@dev-vm`.

The build prints a warning about `microvm.vsock.cid`. This is expected: the VM has no direct channel to systemd on the host.

### What the VM can reach

| Resource | Access |
| --- | --- |
| Public internet | Yes, over IPv4 through the host |
| Home network, tailnet, Docker networks | No |
| Services on the host, including Bifrost and Basalt | No |
| The shared folder | Read and write |
| The host's `/nix/store` | Read only |
| Home folder, credentials, SSH agent, Docker socket | No |

Only the host can connect to the VM. SSH accepts only the configured keys, and nobody can become root in the VM.

The root filesystem is in memory. `/home` is a disk image that survives a restart. Packages that Nix adds in the VM go to a second image, which is emptied at every start. Each image can grow to 32 GiB. They are in `/var/lib/microvms/dev-vm`.

To change the VM, set options under `microvm.vms.dev-vm.config`. For example, `microvm.vms.dev-vm.config.microvm.mem = 16384;` gives it 16 GiB of memory.

### What it does not protect against

- **Files in the shared folder.** Code in the VM can change them. Do not run anything from that folder on the host, and do not open it in an editor that runs project code. Even `git status` can run a command that is set in `.git/config`. Use Git in the VM.
- **Secrets you put in the VM.** Code in the VM can read them and send them to the internet.
- **What is in the Nix store.** The VM can read every package and configuration file in it. Secrets do not belong there.
- **Your internet address.** Traffic from the VM comes from your home connection. If your router answers on its public address, the VM can reach that too.
- **Bugs in the hypervisor, the file sharing service, the host's KVM code or the processor.** Breaking out through these is much harder than out of a container, but it is possible.

### Start over or remove it

To erase everything in the VM, stop it and delete `/var/lib/microvms/dev-vm/home.img`. It gets an empty one at the next start.

To remove the VM, delete the settings above and rebuild. Then delete `/var/lib/microvms/dev-vm`. The shared folder stays.

### Why it uses the normal kernel

Nixpkgs removed its hardened kernel because nobody maintained it. A smaller kernel of our own is not in the binary cache, so every security update would need a long build on `gayming`, and could arrive later. The VM uses the default NixOS kernel with stricter settings, and it stops loading kernel modules after it has started.

## Why this VM came first

It protects against a likely problem: code from the internet that runs under your own account. It needs no extra hardware, changes nothing while it is off, and cannot stop the host from booting. None of that is true for the VMs below.

## VMs that are not built

These follow the idea of [Ghaf](https://github.com/tiiuae/ghaf), which puts each risky part of a system in its own VM. They need PCI passthrough, which gives a whole device to one VM. The host cannot use that device at the same time.

Passthrough works per IOMMU group: all devices in a group have to move together. The groups depend on the mainboard and are not known here. List them on `gayming` with:

```sh
for device in /sys/kernel/iommu_groups/*/devices/*; do
  group=${device%/devices/*}
  echo "group ${group##*/}: $(lspci -nns "${device##*/}")"
done | sort -V
```

### Network VM

The network card would move to a VM that does all routing, so a bug in its driver or in DHCP does not reach the host directly.

- **Needs:** the wired card in an IOMMU group of its own, and a virtual network from the host to the VM. The firewall, Tailscale, Docker, Wake-on-LAN and the fixed home address would all have to be redesigned.
- **Risk:** the host uses one wired connection. If the VM does not start, the host has no wired network, no SSH and no way to download a fix. Wi-Fi could be the way back in, but that card also handles Bluetooth.
- **Gain:** small. The host already accepts few connections, and most traffic is encrypted.

Only try this with a second network card and someone at the keyboard.

### Security VM

The YubiKey and signing keys would live in a VM that only answers requests to sign.

- **Needs:** the YubiKey, or a whole USB controller, passed to the VM. SSH, Git signing, 1Password and `sudo` on the host would then need a way to ask the VM, with a prompt you can trust.
- **Risk:** if the VM does not start, you can lose the ability to log in or sign. A whole USB controller can also take the keyboard and mouse with it.
- **Gain:** small. The YubiKey already keeps its private keys inside and can ask for a touch. Malware on the host could still ask the VM to sign something.

### Browser VM

The browser would run in a VM and show its window on the host.

- **Needs:** a way to show windows, play sound, and share the clipboard, files, camera and screen. Video and WebGL need a graphics card. The RTX 5090 runs the desktop, so it cannot move to a VM. If the processor has built-in graphics, that could be used instead.
- **Risk:** without a graphics card, video and scrolling are slow. Sharing graphics with the host through virtio-gpu is faster, but lets web content reach complicated graphics code on the host.
- **Gain:** potentially the largest of the three, because a browser handles untrusted content all day. Browsers do already have a strong sandbox of their own.

For a page you do not trust, a separate browser profile is the practical choice for now.
