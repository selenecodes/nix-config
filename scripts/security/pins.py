"""Validate committed external pins with only the Python standard library."""

import base64
import json
import re
import subprocess
from pathlib import Path


def check_lock(nodes):
    for name, node in nodes.items():
        pin = node.get("locked", {})
        digest = pin.get("narHash", "")
        if not re.fullmatch(r"[a-f0-9]{40}", pin.get("rev", "")):
            raise ValueError(f"{name} requires a full revision")
        if not digest.startswith("sha256-") or len(base64.b64decode(digest[7:], validate=True)) != 32:
            raise ValueError(f"{name} requires a SHA-256 narHash")


def check_file(path, source):
    for number, line in enumerate(re.sub(r"\\\r?\n", " ", source).splitlines(), 1):
        if path.name.startswith("Dockerfile"):
            match = re.match(r"\s*FROM\s+(?:--platform=\S+\s+)?(\S+)", line, re.I)
            if match and match[1] != "scratch" and not re.fullmatch(r".+@sha256:[0-9a-f]{64}", match[1]):
                raise ValueError(f"{path}:{number} requires an image digest")
        else:
            match = re.match(r"""\s*(?:-\s*)?uses:\s*['"]?([^\s'"]+)""", line)
            if match and not match[1].startswith("./") and not re.fullmatch(r".+@[0-9a-f]{40}", match[1]):
                raise ValueError(f"{path}:{number} requires an action commit")


if __name__ == "__main__":
    lock = json.loads(Path("flake.lock").read_text())
    nodes = lock["nodes"]
    del nodes[lock["root"]]
    check_lock(nodes)
    files = subprocess.check_output(["git", "ls-files", "-z"]).decode().split("\0")
    for filename in filter(None, files):
        path = Path(filename)
        if path.name.startswith("Dockerfile") or (
            filename.startswith(".github/workflows/") and path.suffix in {".yaml", ".yml"}
        ):
            check_file(path, path.read_text())
    print(f"Checked {len(nodes)} flake inputs, tracked Dockerfile bases and workflow action lines")
