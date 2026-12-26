# Repository tests

Run these commands from the repository root. The Nix tests evaluate the
configuration. The Python tests check the gateway code without starting
containers or contacting external services.

```sh
just test                  # Run evaluation tests for the current OS/architecture
just python-test           # Run gateway runtime tests with uv.lock
just verify                # Flake evaluation, formatting, linting, and tests
nix flake check            # Run the sandboxed test derivation for this platform
```

## Run one Nix test group

Use this command to run the DisplayLink group on a supported platform:

```sh
nix run .#nix-unit -- --flake ".#tests.$(nix eval --impure --raw --expr builtins.currentSystem).displaylink"
```

Alternatively, `nix develop` provides the `nix-unit` executable. Select the
current platform's suite to include full native host evaluation:

```sh
nix-unit --flake ".#tests.$(nix eval --impure --raw --expr builtins.currentSystem)"
```

## Find the right test group

- `ai-model.nix`: model validation, optional fields, and defaults.
- `ai-provider.nix`: provider validation and local/active-model rules.
- `ai-catalog.nix`: local models and the authoritative Azure JSON configuration.
- `basalt.nix`: model provisioning, serving settings, socket activation, and gateway routing.
- `feature-targeting.nix`: target selection and invalid target declarations.
- `configurations.nix`: output-name uniqueness, host evaluation, Docker, and Zsh.
- `displaylink.nix`: the laptop's DisplayLink service and kernel-package pairing.
- `security.nix`: kernel hardening and open ports.
- `security-impermanence.nix`: the ephemeral root option, its assertions and the kept state. `security-impermanence-vm.nix` and `security-impermanence-install-vm.nix` start virtual machines and are not part of `just test`; [the guide](../docs/security/impermanence.md#tests) has the commands.
- `security-nix.nix`: who can use the Nix daemon, signatures and build sandboxing.
- `structure.nix`: repository layout and shared Caelestia targeting.

## Add a Nix test

Register new groups in `default.nix`. The
[nix-unit](https://nix-community.github.io/nix-unit/) runner reports each test
separately. Start each test name with `test`. Set `expr` to the expression
you want to evaluate and use `expected` for the result, or `expectedError`
for a validation failure. Use derivation paths or strings for comparisons.

```nix
testEvdiModuleLoaded = {
  expr = builtins.elem "evdi" config.boot.kernelModules;
  expected = true;
};
```

## What the Nix checks run

`modules/framework/testing.nix` exposes `tests.unit`, adds the nix-unit runner
and development shell, and creates `checks.<system>.nix-unit` through the
upstream flake-parts module. Inputs are supplied explicitly to the sandbox;
tests do not fetch dependencies during their execution.

`just test` selects `tests.<current-system>`, running all platform-independent
tests and only host-specific tests matching the current OS and architecture,
including full system evaluation. On x86_64-linux it tests `gayming` and
`rwslaptop`; on aarch64-darwin it tests `studio` and skips the laptop's
DisplayLink tests. The original unfiltered suite remains at `tests.unit`.
The sandboxed suite excludes full host evaluation, which is also covered by
native `eval-nixos-*` and `eval-darwin-*` flake checks. Those evaluate
in the outer Nix evaluator because the host configurations import generated
theme files. Such import-from-derivation cannot build in nix-unit's isolated
evaluation store on macOS, or build Darwin theme generators on Linux. Native
host evaluation checks also run with `nix flake check --no-build`.

Use `just check` to evaluate the configuration and check derivations with
`nix flake check --no-build`. Use `just verify` to also run Ruff, Pyrefly, and
both test suites. The pre-push hook runs `just verify`.

## Run the gateway tests

`tests/python/` tests the launcher, default-deny egress policy, and GitLab MCP
bridge. The tests use made-up credentials and stand-ins for Docker, HTTP, and
standard input and output. The bridge tests pass real MCP messages through
AnyIO memory streams.

`uv run --locked pytest` uses `uv.lock` and reports branch-aware coverage for
all Python scripts under `docker/stacks/bifrost`, with a 95% minimum. It writes
`coverage.xml` and `htmlcov/` locally; these outputs are ignored by Git.
`checks.<system>.python-runtime` runs the same suite offline using the pinned
Nixpkgs Python packages and stores its XML report. The Docker sidecar's runtime
versions are pinned separately, with hashes, in its `requirements.txt` (compiled
from `requirements.in`) and `package-lock.json`.

The Nix tests are evaluation tests. They do not build the host systems, boot VMs, or
validate physical DisplayLink hardware. Runtime integration tests can later
use `pkgs.testers.runNixOSTest` on a Linux builder.
