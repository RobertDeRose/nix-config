"""Tests for the repository's own tool configuration."""

import tomllib
import unittest

from support import ROOT

# Platforms the repository supports, as mise.lock names them.
PLATFORMS = ("macos-arm64", "linux-x64", "linux-arm64")


class MiseLockTest(unittest.TestCase):
    def test_tools_are_locked_for_every_supported_platform(self):
        # mise installs all tools before any task, so one gap breaks every task.
        config = tomllib.loads((ROOT / "mise.toml").read_text())
        lock = tomllib.loads((ROOT / "mise.lock").read_text())
        for tool, options in config["tools"].items():
            # A filter names an OS ("macos") or an OS and architecture ("linux/x64").
            only = options.get("os") if isinstance(options, dict) else None
            for platform in PLATFORMS:
                names = {platform.split("-")[0], platform.replace("-", "/")}
                if only and names.isdisjoint(only):
                    continue
                with self.subTest(tool=tool, platform=platform):
                    entries = lock["tools"].get(tool, [])
                    self.assertTrue(entries, "not in mise.lock")
                    for entry in entries:
                        self.assertIn(f"platforms.{platform}", entry)
