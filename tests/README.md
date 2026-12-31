# Repository tests

The suite uses [nix-unit](https://nix-community.github.io/nix-unit/). Tests are
Nix attribute sets with `expr` and `expected`, or `expectedError` for validation
failures. Each test runs independently and reports its own result.

```sh
just test                        # Run evaluation tests for the current OS/architecture
just test modules.software.git   # Run one file, folder or test
just python-test                 # Run gateway runtime tests with uv.lock
just verify                      # Flake evaluation, formatting, linting, and tests
just vm-test                     # Boot virtual machines to test security (x86_64 Linux only)
just vm-test ssh                 # Run one of those tests
nix flake check                  # Run the sandboxed test derivation for this platform
```

## Where a test goes

`tests/unit/` has the same layout as the repository. The tests for
`modules/software/git.nix` are in `tests/unit/modules/software/git.nix`, and their name is
`modules.software.git`. A large file can have a folder of suites instead, such as
`tests/unit/lib/ai/lib/` for `lib/ai/lib.nix`. Tests that belong to no single file are at the top:

- `gateway.nix`: the checked-in Bifrost configuration.
- `outputs.nix`: the flake outputs, and that every host evaluates completely.
- `structure.nix`: repository layout, shared Caelestia targeting, and that `tests/unit/` mirrors its source.

New files are found automatically, but must be added to Git first.

## When to write one

Not every module needs a test. `outputs.nix` already evaluates every host, which catches a wrong
type, a failed assertion or a missing package. A test that repeats the module (`bat.enable` is
`true`) only fails when someone changes the module on purpose. Write one for:

- A security setting, or something that an update of a flake input can change silently.
- An option that can be off or overridden: test what happens then.
- Logic, such as validation, ordering, or two modules that must agree.

A file is a function that asks for what it needs by name:

- `hosts`, `nixosHosts` and `darwinHosts`: the evaluated hosts of the current platform.
- `gayming`, `rwslaptop` or `studio`: one host. The file is skipped on platforms that cannot evaluate it.
- `lib`, `self` and `includeSystemEvaluation`.

```nix
{
  lib,
  nixosHosts,
}:
lib.mapAttrs (_: host: {
  testCanBeDisabled = {
    expr = (host.extendModules {modules = [{myConfig.zram.enable = false;}];}).config.zramSwap.enable;
    expected = false;
  };
})
nixosHosts
```

Name test attributes with a `test` prefix, and nothing else: nix-unit treats every such name as a
test. Add a comment when the name does not say why the test matters.
Compare derivation paths or strings, not complete derivation attribute sets.

## Flake and commit integration

`modules/framework/testing.nix` exposes `tests.unit`, adds the nix-unit runner
and development shell, and creates `checks.<system>.nix-unit` through the
upstream flake-parts module. Inputs are supplied explicitly to the sandbox;
tests do not fetch dependencies during their execution.

`just test` selects `tests.<current-system>`, running all platform-independent
tests and only host-specific tests matching the current OS and architecture,
including full system evaluation. On x86_64-linux it tests `gayming` and
`rwslaptop`; on aarch64-darwin it tests `studio`. The original unfiltered suite remains at `tests.unit`.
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

`tests/python/` tests the launcher, default-deny egress policy, and GitLab MCP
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
