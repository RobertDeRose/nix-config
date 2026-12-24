"""Tests for the repository's own configuration."""

import shutil
import subprocess
import tempfile
import tomllib
import unittest
from pathlib import Path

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


class LegacyHostTest(unittest.TestCase):
    """Evaluate a Mac that was added before the template used darwinHost."""

    def test_host_can_import_the_home_module_itself(self):
        with tempfile.TemporaryDirectory() as directory:
            flake = Path(directory).resolve() / "flake"
            files = subprocess.run(
                ["git", "ls-files", "-z"],
                cwd=ROOT,
                check=True,
                capture_output=True,
                text=True,
            ).stdout.split("\0")[:-1]
            for file in files:
                (flake / file).parent.mkdir(parents=True, exist_ok=True)
                shutil.copy(ROOT / file, flake / file, follow_symlinks=False)
            host = flake / "hosts/aarch64-darwin/legacy"
            host.mkdir()
            (host / "default.nix").write_text("""{ hmDarwinModule, ... }:
let
  hostUser = {
    username = "tester";
    fullname = "Tester";
    useremail = "tester@localhost";
    githubUsername = "tester";
  };
in
{
  _module.args = hostUser;
  home-manager.extraSpecialArgs = hostUser;
  home-manager.users.tester.imports = [ hmDarwinModule ];
}
""")
            home = "config.home-manager.users.tester.home.homeDirectory"
            result = subprocess.run(
                [
                    "nix",
                    "--extra-experimental-features",
                    "nix-command flakes",
                    "eval",
                    "--raw",
                    f"path:{flake}#darwinConfigurations.legacy.{home}",
                ],
                check=False,
                capture_output=True,
                text=True,
            )
            self.assertEqual(result.stdout, "/Users/tester", result.stderr)
