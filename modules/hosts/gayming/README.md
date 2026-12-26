# Set up the gayming desktop

1. Disable Secure Boot and Fast Boot in the firmware settings.
2. Follow the [NixOS installation guide](../../../NIXOS_INSTALLATION.md).

The desktop uses an NVIDIA RTX 5090 and the Zen kernel.
UWSM manages the Hyprland session with Caelestia. The login service uses greetd with tuigreet.

## Check the desktop

1. Check the session with `systemctl --user status caelestia`.
2. Check the ASUS PA279 display. The resolution must be 3840 × 2160 at approximately 60 Hz.
3. Adjust the brightness in Caelestia to test DDC/CI.
4. Test screen sharing and file selection in the browser. These functions use the Hyprland and GTK portals.
5. Run `nvidia-smi`. If the command fails, check that Secure Boot is off.
6. Start the 1Password SSH agent.
7. Unlock the agent before you sign Git commits.

## Prepare Basalt

The first build requires internet access. It creates a container image and downloads an 18 GiB model pack.
Allow additional disk space for the CUDA build image and the runtime image.
Subsequent starts use the local image and model pack.

1. After the system rebuild, monitor progress with `journalctl -fu basalt-prepare`.
2. If all download attempts fail, run `sudo systemctl restart basalt-prepare`.
3. Check the service on the desktop with `curl --fail http://gayming:8000/health`.

The connection timeout is 30 seconds. A download also stops if the rate stays below 1 KiB/s for two minutes.
The preparation service checks access to the configuration and model files. It does not load the weights into GPU memory.

## Run the local model

Select `basalt/muse-glimmer-1.5:30b` in the Bifrost API.
The first connection starts Basalt. To load the model before the first request, run `basalt-start`.
Wait for the command to report that the model is ready.

Bifrost sends requests to `http://gayming:8000`.
On the desktop, the proxy uses the Docker host gateway, even outside the home network.
The laptop and Mac use the home address `10.10.50.10`.

After 15 minutes without a connection, the proxy stops the container.
The listener stays active for the next request.
A desktop login or the `basalt-stop` command stops both the listener and the container.

### Model limits and GPU memory

| Item | Value |
| --- | --- |
| Muse Glimmer 1.5 | Dense model with 30 billion parameters |
| Maximum context | 1,048,576 tokens |
| Maximum concurrent requests | 16 |
| Shared key and value cache | int8 |
| NVFP4 weights and DFlash 2 drafter | Approximately 16.3 GiB |
| One conversation at maximum context | Approximately 6.9 GiB |
| Memory reserve | 4.5 GiB with `--vram-reserve-mib 4608` |

Concurrent requests share the available cache.
To use Qwen4-35B-A3B again, set `activeModel = qwen` in `lib/ai/basalt/default.nix`.

### Source and storage

The image uses [Basalt](https://github.com/jesdga95/basalt) commit `c76e53e79a4825f6ff9373613e1b87b1bb42e6e5`.
Jesus Gulfo maintains Basalt under the MIT licence.
The upstream Dockerfile uses CUDA 13.0.2 for the `museglimmer` architecture.
System and Python dependency versions can change between image builds.
This development environment has no vulnerability scan results for the container.

The [Muse Glimmer 1.5 pack](https://huggingface.co/jesdga/Muse-Glimmer-1.5-Basalt) uses revision `cc9927ff66a17699b784c3840ca2537e61a841d3`.
Under the Apache-2.0 licence, `jesdga` repackaged the Meta NVFP4 release without changes to the weights.
The installer checks the SHA-256 hash before installation.

Basalt stores runtime data and model packs in `/var/lib/basalt` outside Git and the Nix store.
Each revision has a separate directory. Remove obsolete revisions manually when you no longer need them.
The old `vllm_cache` Docker volume remains available for rollback or manual removal.
