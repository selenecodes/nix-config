# Run the repository tests

Run these commands from the repository root.

```sh
just test                  # Run evaluation tests for the current OS/architecture
just python-test           # Run gateway runtime tests with uv.lock
just verify                # Flake evaluation, formatting, linting, and tests
nix flake check            # Run the sandboxed test derivation for this platform
```

Use `just check` for evaluation only. This command runs `nix flake check --no-build`.
The pre-push hook runs `just verify`. This command also runs Ruff, Pyrefly, the Nix and Python tests, and the installer test.

## Run one Nix test group

On x86_64-linux, run this command for the DisplayLink tests.

```sh
nix run .#nix-unit -- --flake ".#tests.$(nix eval --impure --raw --expr builtins.currentSystem).displaylink"
```

## Run all applicable Nix tests

Run `nix develop` to get `nix-unit`. In the development shell, run this command.

```sh
nix-unit --flake ".#tests.$(nix eval --impure --raw --expr builtins.currentSystem)"
```

Like `just test`, this command selects `tests.<current-system>`.
Each platform runs the common tests and evaluates the full configuration for its own hosts.

| Platform | Hosts | DisplayLink tests |
| --- | --- | --- |
| `x86_64-linux` | `gayming` and `rwslaptop` | Yes |
| `aarch64-darwin` | `studio` | No |

## Find a test group

| File | Checks |
| --- | --- |
| `ai-model.nix` | Model definitions, optional fields, and defaults |
| `ai-provider.nix` | Provider definitions and rules for local and active models |
| `ai-catalog.nix` | Local models and Azure configuration in JSON |
| `basalt.nix` | Model installation, server settings, socket activation, and gateway routes |
| `feature-targeting.nix` | Host selection and invalid targets |
| `configurations.nix` | Unique output names, host evaluation, Docker, and Zsh |
| `displaylink.nix` | Laptop service and compatibility with the kernel package |
| `security.nix` | Kernel protection and open ports |
| `security-impermanence.nix` | Temporary root, configuration checks, and files that survive a restart |
| `security-nix.nix` | Nix daemon access, signatures, and build isolation |
| `structure.nix` | Repository layout and shared Caelestia targets |

## Add a Nix test

1. Register each new group in `default.nix`.
2. Start each test name with `test`.
3. Set `expr` to the expression for the test.
4. Set `expected` to the correct result. For a validation failure, use `expectedError` instead.
5. Use paths or strings to compare derivations.

The [nix-unit runner](https://nix-community.github.io/nix-unit/) reports each result separately.

```nix
testEvdiModuleLoaded = {
  expr = builtins.elem "evdi" config.boot.kernelModules;
  expected = true;
};
```

## Run the gateway tests

Run `uv run --locked pytest` to use the versions in `uv.lock`.
The tests in `tests/python/` check the launcher, the outgoing traffic policy, and the GitLab MCP bridge.
The policy blocks traffic by default.

The tests simulate credentials, Docker calls, HTTP, and standard input and output.
The bridge tests use real MCP messages and AnyIO memory streams.
The tests start no containers and contact no external services.

The coverage check includes branches in all Python scripts under `docker/stacks/bifrost`.
The minimum coverage is 95%. Git ignores the local reports in `coverage.xml` and `htmlcov/`.
The offline check `checks.<system>.python-runtime` uses fixed Nixpkgs versions and saves the XML report.

The sidecar uses separate runtime versions and hashes in `requirements.txt` and `package-lock.json`.
The source for `requirements.txt` is `requirements.in`.

## How the Nix sandbox works

The file `modules/framework/testing.nix` provides the complete suite at `tests.unit`, the runner, and the development shell.
The flake-parts module creates `checks.<system>.nix-unit`.
The sandbox receives all inputs before the tests start.

The sandbox excludes full host evaluation. Host configurations import generated theme files.
The isolated nix-unit store on macOS cannot build these files.
Linux cannot build the Darwin theme generators.
The native `eval-nixos-*` and `eval-darwin-*` checks use the outer Nix evaluator instead.
These checks also run with `nix flake check --no-build`.

## Test a running system

Nix evaluation does not build host systems, start virtual machines, or test physical DisplayLink hardware.
Run the [virtual machine tests](../docs/security/impermanence.md#tests) separately from `just test`.
The files are `security-impermanence-vm.nix` and `security-impermanence-install-vm.nix`.
For additional integration tests, use `pkgs.testers.runNixOSTest` on a Linux builder.
