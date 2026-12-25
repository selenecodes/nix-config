"""Run the USB rule generator with a stand-in for USBGuard and synthetic devices."""

import os
import shutil
import subprocess  # ruff: ignore[suspicious-subprocess-import]
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]
BASH = shutil.which("bash") or "bash"
TAIL = 'parent-hash "p=" via-port "{port}" with-interface {interface} {connect}'
CONNECT = 'with-connect-type "hotplug"'

pytestmark = pytest.mark.skipif(
    sys.platform != "linux", reason="USBGuard only runs on Linux"
)


def _rule(
    device: str, name: str, port: str, interface: str = "03:01:01", serial: str = ""
) -> str:
    """
    Build a rule as `usbguard generate-policy --with-ports` prints it.

    Returns
    -------
    One rule. The hash is the name of the device, without spaces and quotes.
    """
    digest = "".join(filter(str.isalnum, name))
    head = f'allow id {device} serial "{serial}" name "{name}" hash "{digest}="'
    tail = TAIL.format(port=port, interface=interface, connect=CONNECT)
    return f"{head} {tail}"


ROOT_HUB = _rule(
    "1d6b:0002", "xHCI Host Controller", "usb1", "09:00:00", "0000:00:14.0"
)
KEYBOARD = _rule("1111:2222", "Keyboard", "1-2", "{ 03:01:01 03:00:00 }", "SECRET123")
SECURITY_KEY = _rule("3333:4444", "Security key", "1-3")
SAME_KEY = _rule("3333:4444", "Security key", "1-4")
ODD_NAME = _rule("5555:6666", r"Odd parent-hash \"x\" # name", "1-5", serial="ODD")


def _run(
    tmp_path: Path, rules: list[str], *flags: str
) -> subprocess.CompletedProcess[str]:
    """
    Run the generator while `usbguard` prints the given rules.

    Returns
    -------
    The finished process with its output.
    """
    output = tmp_path / "policy"
    output.write_text("\n".join(rules) + "\n", encoding="utf-8")
    fake = tmp_path / "usbguard"
    fake.write_text(
        f'#!{BASH}\n[[ $* == "generate-policy --with-ports" ]] && cat {output}\n',
        encoding="utf-8",
    )
    fake.chmod(0o700)
    return subprocess.run(  # ruff: ignore[subprocess-without-shell-equals-true]
        [BASH, str(ROOT / "scripts/usbguard-rules.sh"), *flags],
        env={"PATH": f"{tmp_path}{os.pathsep}{os.environ['PATH']}"},
        capture_output=True,
        check=False,
        text=True,
    )


def _allowed(stdout: str) -> list[str]:
    """
    Select the device rules, without the first one for controllers.

    Returns
    -------
    The rules in order.
    """
    return [line for line in stdout.splitlines() if line.startswith("allow ")][1:]


def test_full_rules_identify_the_device(tmp_path: Path) -> None:
    """Keep every stable property, and leave out where the device is connected."""
    result = _run(tmp_path, [ROOT_HUB, KEYBOARD, SECURITY_KEY, SAME_KEY, ODD_NAME])
    assert result.returncode == 0
    assert _allowed(result.stdout) == [
        (
            'allow id 1111:2222 serial "SECRET123" name "Keyboard" hash "Keyboard="'
            " with-interface { 03:01:01 03:00:00 }"
        ),
        (
            'allow id 3333:4444 serial "" name "Security key" hash "Securitykey="'
            " with-interface 03:01:01"
        ),
        (
            r'allow id 5555:6666 serial "ODD" name "Odd parent-hash \"x\" # name"'
            ' hash "Oddparenthashxname=" with-interface 03:01:01'
        ),
    ]
    assert result.stdout.count('add: via-port "1-3"') == 1
    assert "PUBLIC" in result.stderr


def test_hash_only_rules_hold_no_serial_or_name(tmp_path: Path) -> None:
    """Keep private details out of the text that goes into the repository."""
    result = _run(tmp_path, [ROOT_HUB, KEYBOARD, SECURITY_KEY], "--hash-only")
    assert result.returncode == 0
    assert _allowed(result.stdout) == [
        'allow hash "Keyboard="',
        'allow hash "Securitykey="',
    ]
    assert "SECRET123" not in result.stdout + result.stderr
    assert 'name "Keyboard" in port "1-2"' in result.stderr


@pytest.mark.parametrize("rules", [[ROOT_HUB], ["allow something else"]])
def test_no_usable_devices_is_an_error(tmp_path: Path, rules: list[str]) -> None:
    """Never look successful without a device, or with a rule that is not understood."""
    assert _run(tmp_path, rules).returncode == 1


def test_unknown_flag_is_an_error(tmp_path: Path) -> None:
    """Reject a mistyped flag, which could otherwise print serial numbers."""
    result = _run(tmp_path, [KEYBOARD], "--hash")
    assert result.returncode == 2  # ruff: ignore[magic-value-comparison]
    assert not result.stdout
