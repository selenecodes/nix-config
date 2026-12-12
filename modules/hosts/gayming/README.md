# Gayming NixOS installation

NixOS configuration for a gaming desktop with an NVIDIA RTX 5090, Hyprland, Caelestia, greetd with tuigreet, UWSM, and the Zen kernel.

See the [NixOS installation guide](../../../NIXOS_INSTALLATION.md). Disable Secure Boot and Fast Boot in BIOS or UEFI before you install this host.

## Checks after installation

- Check the Hyprland and Caelestia session with `systemctl --user status caelestia`.
- Confirm that the ASUS PA279 runs at 3840x2160 near 60 Hz and that Caelestia can change brightness over DDC or CI.
- Verify that browser screen sharing and file selection use the Hyprland and GTK portals.
- Run `nvidia-smi`. If it fails, check that Secure Boot is disabled.
- Start and unlock the 1Password SSH agent before Git signing.

## Local inference

The Nix-managed Bifrost gateway serves `basalt/qwen4:35b-a3b` through its existing
API. Basalt listens on `10.10.50.10:8000` on this host; the gateway's egress proxy
resolves `gayming` to that address. The engine starts on the first connection and
stops after 15 minutes without connections, and it is stopped when you log into the
desktop session (`basalt-start` and `basalt-stop` control it by
hand). The serving context is 262,144 tokens, with int8 KV cache and up to 16
concurrent requests.

After rebuilding, follow provisioning with `journalctl -fu basalt-prepare`.
The first run builds the upstream container and downloads a 43 GiB model pack.
Allow additional disk space for the CUDA build image and runtime image.
Provisioning requires internet access; later starts reuse the image and pack.
Check readiness with `curl --fail http://10.10.50.10:8000/health`.

Basalt source is pinned to commit `f16feaf794f3d8caa1887e9bfc076a8f355d7778`
from [jesdga95/basalt](https://github.com/jesdga95/basalt) (MIT, maintained by Jesus
Gulfo). Its upstream Dockerfile is built for `qwen4exp` with CUDA 13.0.2, matching
the documented release runtime. Upstream system and Python dependencies are
resolved during the image build; the image is not a fully reproducible Nix build.
No container vulnerability scan has been run in this development environment.

The [Qwen4 pack](https://huggingface.co/jesdga/Qwen4-35B-A3B-Basalt) (Apache-2.0,
maintained by `jesdga`) is pinned to revision
`5ce31031dfdbb3f7d3a1c04604162d2ec108caa8` and SHA-256 verified before installation.
Model packs and runtime state remain under `/var/lib/basalt`, not in Git or the
Nix store. New revisions use separate model directories; the host owner must
remove obsolete revisions when no longer needed. The old `vllm_cache` Docker
volume is left intact for manual cleanup or rollback.
