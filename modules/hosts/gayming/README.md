# Set up the gayming desktop

Turn off Secure Boot and Fast Boot in the firmware settings, then follow
the [NixOS installation guide](../../../NIXOS_INSTALLATION.md).

This desktop uses an NVIDIA RTX 5090 and the Zen kernel. It runs Hyprland and
Caelestia with UWSM and uses greetd with tuigreet for login.

## Checks after installation

- Check the Hyprland and Caelestia session with `systemctl --user status caelestia`.
- Confirm that the ASUS PA279 runs at 3840x2160 near 60 Hz and that Caelestia can change brightness over DDC or CI.
- Verify that browser screen sharing and file selection use the Hyprland and GTK portals.
- Run `nvidia-smi`. If it fails, check that Secure Boot is disabled.
- Start and unlock the 1Password SSH agent before Git signing.

## Run the local model

Use the Bifrost API to access `basalt/muse-glimmer-1.5:30b`, a dense
30-billion-parameter model. Bifrost sends requests to `http://gayming:8000`.
On the desktop, the Bifrost proxy uses Docker's host gateway to find
`gayming`, even away from home. The laptop and Mac use the desktop's home
address (`10.10.50.10`).

The first connection starts Basalt. To load the model ahead of time, run
`basalt-start` and wait for it to report readiness.

After 15 minutes without connections, the proxy stops the container and keeps
listening for the next request. Logging in to the desktop or running
`basalt-stop` stops both the container and the listener.

### Context and GPU memory

The serving context is 1,048,576 tokens (the model's maximum), with int8 KV
cache and up to 16 concurrent requests. On the RTX 5090 the NVFP4 weights and the
DFlash 2 drafter take about 16.3 GiB and one full-length conversation about 6.9 GiB;
`--vram-reserve-mib 4608` keeps 4.5 GiB of the card free, and extra concurrent
requests share the KV pool within that limit. To go back to Qwen4-35B-A3B, set
`activeModel = qwen` in `lib/ai/basalt/default.nix`.

### First download and readiness

After rebuilding, watch the setup logs with `journalctl -fu basalt-prepare`.
The first run builds the upstream container and downloads an 18 GiB model pack.
Allow additional disk space for the CUDA build image and runtime image.
Provisioning requires internet access; later starts reuse the image and pack.
Downloads time out after 30 seconds trying to connect or two minutes below
1 KiB/s. If retries run out, run `sudo systemctl restart basalt-prepare` to
resume. Preparation checks that the container can read the config and model
without loading GPU weights.
Check readiness on the desktop with `curl --fail http://gayming:8000/health`.

### Source, model, and storage

The build uses Basalt commit `c76e53e79a4825f6ff9373613e1b87b1bb42e6e5`
from [jesdga95/basalt](https://github.com/jesdga95/basalt) (MIT, maintained by Jesus
Gulfo). Its upstream Dockerfile is built for the active model's architecture (`museglimmer`) with CUDA 13.0.2, matching
the documented release runtime. Upstream system and Python dependencies are
resolved during the image build, so the build can pick up different dependency versions.
No container vulnerability scan has been run in this development environment.

The [Muse Glimmer 1.5 pack](https://huggingface.co/jesdga/Muse-Glimmer-1.5-Basalt)
(Apache-2.0, Meta's NVFP4 release repacked bit for bit by `jesdga`) is pinned to
revision `cc9927ff66a17699b784c3840ca2537e61a841d3` and SHA-256 verified before installation.
Model packs and runtime state remain under `/var/lib/basalt`, not in Git or the
Nix store. New revisions use separate model directories; the host owner must
remove obsolete revisions when no longer needed. The old `vllm_cache` Docker
volume is left intact for manual cleanup or rollback.
