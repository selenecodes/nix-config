flake_dir := justfile_directory()
set positional-arguments

# Switch darwin configuration (shows the diff and asks before activating)
darwin-build device:
  #!/usr/bin/env bash
  set -euo pipefail
  [[ "$1" =~ ^[A-Za-z0-9_-]+$ ]] || { echo "invalid device name" >&2; exit 2; }
  nh darwin switch "{{flake_dir}}" --hostname "$1" --ask

# Switch nixos configuration (shows the diff and asks before activating)
nixos-build device:
  #!/usr/bin/env bash
  set -euo pipefail
  [[ "$1" =~ ^[A-Za-z0-9_-]+$ ]] || { echo "invalid device name" >&2; exit 2; }
  nh os switch "{{flake_dir}}" --hostname "$1" --ask

# Auto-detect and switch current system
build device:
  #!/usr/bin/env bash
  set -euo pipefail
  if [[ "$OSTYPE" == "darwin"* ]]; then
    just darwin-build "$1"
  else
    just nixos-build "$1"
  fi

# Build and show the diff without activating
preview device:
  #!/usr/bin/env bash
  set -euo pipefail
  [[ "$1" =~ ^[A-Za-z0-9_-]+$ ]] || { echo "invalid device name" >&2; exit 2; }
  if [[ "$OSTYPE" == "darwin"* ]]; then
    nh darwin build "{{flake_dir}}" --hostname "$1"
  else
    nh os build "{{flake_dir}}" --hostname "$1"
  fi

# Set as boot default without activating; use after kernel/NVIDIA updates, then reboot
boot device:
  #!/usr/bin/env bash
  set -euo pipefail
  [[ "$1" =~ ^[A-Za-z0-9_-]+$ ]] || { echo "invalid device name" >&2; exit 2; }
  if [[ "$OSTYPE" == "darwin"* ]]; then
    echo "nix-darwin has no boot-only activation; use: just build $1" >&2
    exit 2
  fi
  nh os boot "{{flake_dir}}" --hostname "$1" --ask

# Update flake inputs, show the diff and ask before activating
upgrade device:
  #!/usr/bin/env bash
  set -euo pipefail
  [[ "$1" =~ ^[A-Za-z0-9_-]+$ ]] || { echo "invalid device name" >&2; exit 2; }
  if [[ "$OSTYPE" == "darwin"* ]]; then
    nh darwin switch "{{flake_dir}}" --hostname "$1" --update --ask
  else
    nh os switch "{{flake_dir}}" --hostname "$1" --update --ask
  fi

# Check flake configuration
check:
  nix flake check --no-build {{flake_dir}}

# Run the Nix evaluation test suite for the current platform and architecture
test suite="":
  #!/usr/bin/env bash
  set -euo pipefail
  system=$(nix eval --impure --raw --expr builtins.currentSystem)
  args=()
  if [[ -n ${1:-} ]]; then args=(-A "$1"); fi
  nix run "{{flake_dir}}#nix-unit" -- --flake "{{flake_dir}}#tests.$system" "${args[@]}"

# Build Markdown and JSON references for this platform
option-docs:
  nix build --no-link --print-out-paths "{{flake_dir}}#option-docs"

# Format all Nix files and fix issues
format:
  alejandra {{flake_dir}}

# Check all Nix files for formatting issues
format-check:
  alejandra --check {{flake_dir}}

# Lint Nix files (structural + dead code)
lint:
  statix check {{flake_dir}}
  deadnix --fail {{flake_dir}}

# Run runtime tests with the locked development dependencies
python-test:
  uv run --locked pytest

# Check Python formatting, lint and source security with the locked Ruff
python-lint:
  uv run --locked ruff check docker/stacks/bifrost tests/python
  uv run --locked ruff format --check docker/stacks/bifrost tests/python

# Type-check the Python scripts and tests
python-typecheck:
  uv run --locked pyrefly check

installer-test:
  bash tests/installer/installer.sh

security-report-test:
  bash tests/integration/security-report.sh

# Boot small virtual machines to test security; add a name to run one test (needs x86_64 Linux with KVM)
vm-test name="all":
  nix build --no-link --print-build-logs "{{flake_dir}}#legacyPackages.x86_64-linux.vm-tests.$1"

# Run linting, formatting, and all test suites
verify: check format-check lint test python-lint python-typecheck python-test installer-test security-report-test

# Print the security state of this host; add --full for vulnerabilities and store damage (slow)
security-report *flags:
  bash scripts/security-report.sh "$@"

# Install the Git hooks
hooks-install:
  git -C {{flake_dir}} config core.hooksPath .githooks

# Clean up old generations (same policy as the weekly timer; asks first)
clean:
  nh clean all --keep 5 --keep-since 7d --ask

# List system generations
versions:
  #!/usr/bin/env bash
  if [[ "$OSTYPE" == "darwin"* ]]; then
    sudo darwin-rebuild --list-generations
  else
    nh os info
  fi

# Rollback to previous generation
rollback:
  #!/usr/bin/env bash
  if [[ "$OSTYPE" == "darwin"* ]]; then
    sudo darwin-rebuild switch --rollback
  else
    nh os rollback
  fi

# List available firmware updates (hosts with fwupd enabled)
firmware:
  #!/usr/bin/env bash
  set -uo pipefail
  command -v fwupdmgr >/dev/null || { echo "fwupd is not enabled on this host" >&2; exit 2; }
  # Exit code 2 means "nothing to do" (metadata current, no updates).
  fwupdmgr refresh || [[ $? -eq 2 ]] || exit 1
  fwupdmgr get-updates || [[ $? -eq 2 ]] || exit 1

# Install firmware updates (asks per device; some apply on reboot)
firmware-update:
  #!/usr/bin/env bash
  set -uo pipefail
  command -v fwupdmgr >/dev/null || { echo "fwupd is not enabled on this host" >&2; exit 2; }
  fwupdmgr update || [[ $? -eq 2 ]] || exit 1

# Audit this host with Lynis. Requires sudo and writes audit results in /var/log
lynis-audit *flags:
  #!/usr/bin/env bash
  set -euo pipefail
  # Built as the normal user, so only Lynis itself runs as root.
  package=$(nix build --no-link --print-out-paths --inputs-from "{{flake_dir}}" nixpkgs#lynis)
  sudo "$package/bin/lynis" audit system "$@"
