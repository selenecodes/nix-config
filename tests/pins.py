import runpy
import unittest
from pathlib import Path

pins = runpy.run_path("scripts/security/pins.py")


class PinTests(unittest.TestCase):
    def test_incomplete_lock(self):
        for lock in [{}, {"rev": "a" * 40, "narHash": "sha256-AA=="}]:
            with self.assertRaises(ValueError):
                pins["check_lock"]({"pkg": {"locked": lock}})

    def test_moving_tags(self):
        for file, line in [("Dockerfile", "FROM --platform=linux/amd64 image:latest"),
                           ("ci.yml", "  - uses: 'actions/checkout@v4'")]:
            with self.assertRaises(ValueError):
                pins["check_file"](Path(file), line)


unittest.main()
