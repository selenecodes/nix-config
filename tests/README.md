# Repository tests

The suite uses [nix-unit](https://nix-community.github.io/nix-unit/). Tests are
Nix attribute sets with `expr` and `expected`, or `expectedError` for validation
failures. Each test runs independently and reports its own result.

```sh
just test                  # Run evaluation tests for the current OS/architecture
just python-test           # Run gateway runtime tests with uv.lock
just verify                # Flake evaluation, formatting, linting, and tests
just vm-test               # Boot virtual machines to test security (x86_64 Linux only)
just vm-test ssh           # Run one of those tests
nix flake check            # Run the sandboxed test derivation for this platform
```

Run one group directly:

```sh
nix run .#nix-unit -- --flake ".#tests.$(nix eval --impure --raw --expr builtins.currentSystem).displaylink"
```

Alternatively, `nix develop` provides the `nix-unit` executable. Select the
current platform's suite to include full native host evaluation:

```sh
nix-unit --flake ".#tests.$(nix eval --impure --raw --expr builtins.currentSystem)"
```

## Test groups

- `ai-model.nix`: model validation, optional fields, and defaults.
- `ai-provider.nix`: provider validation and local/active-model rules.
- `ai-catalog.nix`: local models and the authoritative Azure JSON configuration.
- `basalt.nix`: model provisioning, serving settings, socket activation, and gateway routing.
- `unit/modules/framework/modules.nix`: target selection and invalid target declarations.
- `configurations.nix`: output-name uniqueness, host evaluation, Docker, and Zsh.
- `unit/modules/software/displaylink.nix`: the laptop's DisplayLink service and kernel-package pairing.
- `security-apparmor.nix`: the apparmor.d module from security.nix, its modes and its cache.
- `security.nix`: [nix-mineral](../docs/security/nix-mineral.md) module rules, kernel settings, desktop exceptions and open ports.
- `security-boot.nix`: Secure Boot, and the laptop's YubiKey disk unlock, both off and on.
- `security-impermanence.nix`: the ephemeral root option, its assertions and the kept state. `security-impermanence-vm.nix` and `security-impermanence-install-vm.nix` start virtual machines and are not part of `just test`; [the guide](../docs/security/impermanence.md#tests) has the commands.
- `unit/modules/config/security/nix.nix`: who can use the Nix daemon, signatures and build sandboxing.
- `repository/structure.nix`: repository layout and shared Caelestia targeting.

Register new groups in `default.nix`. Name test attributes with a `test` prefix.
Compare derivation paths or strings, not complete derivation attribute sets.

```nix
testEvdiModuleLoaded = {
  expr = builtins.elem "evdi" config.boot.kernelModules;
  expected = true;
};
```

## Flake and commit integration

`modules/framework/testing.nix` exposes `tests.unit`, adds the nix-unit runner
and development shell, and creates `checks.<system>.nix-unit` through the
upstream flake-parts module. Inputs are supplied explicitly to the sandbox;
tests do not fetch dependencies during their execution.

`just test` selects `tests.<current-system>`, running all platform-independent
tests and only host-specific tests matching the current OS and architecture,
including full system evaluation. On x86_64-linux it tests `gayming` and
`rwslaptop`; on aarch64-darwin it tests `studio` and skips the laptop's
DisplayLink tests. The original unfiltered suite remains at `tests.unit`.
The sandboxed suite skips the two generated module list tests because
nix-mineral fetches the pinned secureblue list during evaluation. Run
`just test` to include them. Full host evaluation is covered by
native `eval-nixos-*` and `eval-darwin-*` flake checks. Those evaluate
in the outer Nix evaluator because the host configurations import generated
theme files. Such import-from-derivation cannot build in nix-unit's isolated
evaluation store on macOS, or build Darwin theme generators on Linux. Native
host evaluation checks also run with `nix flake check --no-build`.

`just check` uses `nix flake check --no-build`, so it evaluates configuration
and check derivations but does not run the tests. The pre-commit hook calls
`just verify`, which runs the Ruff and Pyrefly checks and both test suites.

## Gateway runtime tests

`tests/unit/docker/stacks/bifrost/` tests the launcher, default-deny egress policy, and GitLab MCP
bridge. All credentials are synthetic. Docker process calls and HTTP/stdio
transport boundaries are replaced; bridge tests use real MCP messages and
AnyIO memory streams. Tests never start containers or contact external services.

`uv run --locked pytest` uses `uv.lock` and reports branch-aware coverage for
all Python scripts under `docker/stacks/bifrost`, with a 95% minimum. It writes
`coverage.xml` and `htmlcov/` locally; these outputs are ignored by Git.
`checks.<system>.python-runtime` runs the same suite offline using the pinned
Nixpkgs Python packages and stores its XML report. The Docker sidecar's runtime
versions are pinned separately, with hashes, in its `requirements.txt` (compiled
from `requirements.in`) and `package-lock.json`.

## Virtual machine tests

The other Nix tests only evaluate the configuration. The tests in `tests/vm/`
boot it, using `pkgs.testers.runNixOSTest`, and check what a running system does:

- `ssh.nix`: who can log in, and from which networks SSH can be reached.
- `kernel.nix`: kernel parameters, sysctls, blocked modules, BPF and user namespaces.
- `system.nix`: listening ports, file permissions and `sudo`.

They are not part of `just verify`, the flake checks or CI, because they are slow.
Nix needs `/dev/kvm` for them. A trusted Nix user can also run them without it, by adding
`--option system-features "nixos-test benchmark big-parallel uid-range kvm"` to `nix build`.
QEMU then emulates the CPU, which takes 5 to 20 minutes per test.

To add a test, put a file in `tests/vm/`. Every `.nix` file there is registered
under its own name, so `tests/vm/apparmor.nix` runs with `just vm-test apparmor`.
New files must be added to Git first. A file returns the test itself, without
calling `runNixOSTest`:

```nix
{host, feature, ...}: {
  nodes.machine.imports = [host (feature "config/security/apparmor.nix")];
  testScript = ''
    machine.start()
    # Without KVM, booting takes longer than the 5 minutes that the other commands wait.
    machine.wait_for_console_text("Reached target Multi-User System")
    machine.succeed("aa-status --enabled")
  '';
}
```

- `host` is a small `gayming`: its kernel, kernel settings, firewall, SSH and user.
- `feature "<path below modules/>"` is the NixOS module which that file gives `gayming`.
- `hostConfig` is the evaluated configuration of the real `gayming`.

`host` leaves out the hardware, NVIDIA, desktop, containers and secrets. The tests
therefore say nothing about programs that those parts start, such as their
listening ports. Use `just security-report` on the machine itself for that.
