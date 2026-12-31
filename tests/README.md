# Testing a configuration change

Add a feature following the [targeting guide](../docs/refactors/feature-targeting.md).
For each `modules/<path>.nix`, create `tests/<path>.nix`, including every
`default.nix`. Mirror library files under `tests/lib/`. Add new files to Git
before running flake commands so Nix can see them.

| Directory under tests | Responsibility |
| --- | --- |
| config, fonts, framework, hosts, software | Mirrored module behavior and regressions |
| lib | Mirrored library contracts, including generated validation cases |
| repository | Layout, option validation and architectural invariants |
| integration | Interactions such as gateway routing, boot ordering and trust across modules |
| installer | Installer scenarios with disposable files and stubbed disk tools |
| python | Python runtime tests and source conventions |
| vm | Runtime security and installation checks |

The [VM suites](#virtual-machine-tests) exercise security at boot. The
[impermanence guide](../docs/security/impermanence.md#tests) covers the
separate installation and reboot tests in vm/impermanence/.

## Running checks

```sh
just test                                      # Native and platform-independent suites
just test software-git                         # All native Git cases
just test software-git.gayming.testGitHonorsExplicitSshKeyAndSigner  # Linux
just test framework-modules.testRejectsEmptyTargets
just python-test
just installer-test
just verify                                    # Local pre-push checks
nix flake check                                # Build native checks, including the reference
just option-docs                               # Print the reference directory
```

[Discovery](../scripts/tests.nix) lives outside the suite tree. Each Nix file
except those in `vm/` returns a function producing [nix-unit](https://nix-community.github.io/nix-unit/)
tests. Remove the final `.nix` and replace slashes and dots with hyphens for
the suite ID. The full identifier includes the suite, optional groups such as
host names, and the leaf. Discovery rejects collisions, dotted groups, malformed
leaves and empty suites before filtering hosts. Only test leaves may start
with `test`. List available choices with

```sh
nix eval --json ".#tests.$(nix eval --impure --raw --expr builtins.currentSystem)" --apply builtins.attrNames
```

`just test` selects `tests.<system>`. Linux covers gayming and rwslaptop,
and Apple Silicon covers studio. The unfiltered `tests.unit` includes both
platforms. The sandboxed nix-unit check excludes full system derivations.
Native `eval-nixos-*` and `eval-darwin-*` checks force them in the outer
evaluator because theme generation can require native builds. `just check`
only evaluates flake checks. CI also builds the reference and runs the native
suite on both platforms. Linux jobs run the installer, Python checks and linters.

## Writing a suite

```nix
{forHosts}:
forHosts "all" ({home, ...}: {
  # This test tests editor selection to ensure terminal tools open a console editor.
  testNeovimRemainsDefaultEditor = {
    expr = home.programs.neovim.defaultEditor;
    expected = true;
  };
})
```

Use `linuxHosts` for whole suites comparing both NixOS systems. Use `forHosts` with `"all"`, `"linux"`, `"darwin"` or an explicit list of output
names. The callback can request `name`, `host`, `config`, `pkgs`, `darwin`,
`home` (the primary user), `hasPackage` and `hasCask`. For simple single-facet
modules, `homeContribution` isolates the selected Home Manager settings from
unrelated packages that require native builds. Test merging and overrides on
the actual host with `host.extendModules`. Compare derivation paths instead of
recursively comparing packages. For rejection cases supply `expectedError`
with a diagnostic pattern or error type.

Use descriptive `testCamelCase` leaves and Python `test_snake_case` functions.
Immediately precede each case, including shell scenarios and generators, with
`# This test tests … to ensure …`. Place Python comments before decorators.
Explain what a failure would break. Cite historical failures only with evidence.
The [source checks](python/test_conventions.py) recognize common declarations
and literal placeholders. Review generated names, purpose and behavioral
coverage manually as well.

Exercise defaults, activation, opt-out, package exclusion, overrides, merging,
boundary values and invalid inputs where applicable. Check all supported
platforms and exclusions on unintended hosts. Verify generated files, services,
environment variables and security restrictions. Keep regressions with their
owner. See [option standards and exceptions](../modules/framework/README.md).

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

SSH tests cover `software/openssh.nix`. Kernel and system tests cover
`config/security/nix-mineral.nix` and host policy. The separate tests in
`vm/impermanence/` cover `config/security/impermanence.nix` and the disk layout.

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
