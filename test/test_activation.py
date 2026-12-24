"""Tests for the Home Manager activation helpers."""

import fcntl
import json
import subprocess
import sys
import tomllib
import unittest
from pathlib import Path

from support import ROOT, FixtureTestCase

SEED_TOML = ROOT / "home/activation/seed_toml.py"
SSH_INCLUDE = ROOT / "home/activation/ssh-include.sh"
INCLUDE_PATH = "~/.ssh/config.d/nix.conf"
INCLUDE = f"Include {INCLUDE_PATH}"


class SeedTomlTest(FixtureTestCase):
    """Seed defaults without taking ownership of user settings."""

    def setUp(self):
        super().setUp()
        self.target = self.home / "config.toml"

    def test_fills_missing_defaults(self):
        idle = "idle-shutdown-seconds"
        prompt = "skip-shell-integration-prompt"
        defaults = {"plugin": {"compose": {idle: 30}}, prompt: True}
        inputs = [
            "",
            f"  {prompt} = false\n[plugin.compose] # keep\n  {idle} = 95\n",
            f"[plugin.other]\n{idle} = 5\n{prompt} = false\n",
            "[plugin.compose] # keep\nother = 5\n",
            "plugin.compose.other = 5\n",
            "plugin = { compose = { other = 5 } }\n",
        ]
        for content in inputs:
            with self.subTest(content=content):
                self.target.write_text(content)
                self.target.chmod(0o640)
                expected = tomllib.loads(content)
                expected.setdefault(prompt, True)
                expected.setdefault("plugin", {}).setdefault("compose", {}).setdefault(
                    idle, 30
                )
                args = (sys.executable, SEED_TOML, self.target, json.dumps(defaults))
                self.invoke(*args)
                first = self.target.read_text()
                self.assertEqual(tomllib.loads(first), expected)
                self.assertEqual(self.target.stat().st_mode & 0o777, 0o640)
                if "# keep" in content:
                    self.assertIn("# keep", first)
                self.invoke(*args)
                self.assertEqual(self.target.read_text(), first)

    def test_scalar_is_not_replaced_by_default_table(self):
        self.target.write_text("plugin = 5 # mine\n")
        self.invoke(
            sys.executable, SEED_TOML, self.target, '{"plugin":{"idle":30},"new":1}'
        )
        content = self.target.read_text()
        self.assertEqual(tomllib.loads(content), {"plugin": 5, "new": 1})
        self.assertIn("plugin = 5 # mine\n", content)

    def test_lock_waits_for_application_save(self):
        self.target.write_text("# existing settings\n")
        with self.target.with_suffix(".toml.lock").open("a+") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            with subprocess.Popen(
                [
                    sys.executable,
                    SEED_TOML,
                    self.target,
                    '{"skip-shell-integration-prompt":true}',
                    "--lock",
                ],
                env=self.env,
            ) as process:
                try:
                    with self.assertRaises(subprocess.TimeoutExpired):
                        process.wait(timeout=0.5)
                    saved = self.home / "save.toml"
                    saved.write_text(
                        '[projects.example]\nworktree-path = "../example"\n'
                    )
                    saved.replace(self.target)
                finally:
                    fcntl.flock(lock, fcntl.LOCK_UN)
                self.assertEqual(process.wait(timeout=5), 0)
        settings = tomllib.loads(self.target.read_text())
        self.assertEqual(settings["projects"]["example"]["worktree-path"], "../example")
        self.assertTrue(settings["skip-shell-integration-prompt"])

    def test_invalid_toml_survives(self):
        self.target.write_text("bad = [")
        result = self.invoke(
            sys.executable, SEED_TOML, self.target, '{"key":1}', check=False
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.target.read_text(), "bad = [")

    def test_unusable_directory_is_reported(self):
        (self.home / "file").touch()
        target = self.home / "file/config.toml"
        result = self.invoke(
            sys.executable, SEED_TOML, target, '{"key":1}', check=False
        )
        self.assertEqual(result.returncode, 1)
        self.assertTrue(result.stderr.startswith(f"Cannot seed {target}: "))

    def test_external_link_survives(self):
        self.target.write_text("bad = [")
        link = self.home / "external.toml"
        link.symlink_to(self.target)
        self.invoke(sys.executable, SEED_TOML, link, '{"key":1}')
        self.assertTrue(link.is_symlink())
        self.assertEqual(self.target.read_text(), "bad = [")

    def test_read_only_file_survives(self):
        self.target.write_text("key = 0\n")
        self.target.chmod(0o440)
        for flags in ((), ("--lock",)):
            with self.subTest(flags=flags):
                self.invoke(sys.executable, SEED_TOML, self.target, '{"new":1}', *flags)
                self.assertEqual(self.target.read_text(), "key = 0\n")
                self.assertEqual(self.target.stat().st_mode & 0o777, 0o440)

    def test_managed_config_needs_no_lock(self):
        self.target.symlink_to(self.home / "external.toml")
        self.invoke(sys.executable, SEED_TOML, self.target, "{}", "--lock")
        self.assertTrue(self.target.is_symlink())
        self.assertFalse(self.target.with_suffix(".toml.lock").exists())


class SshIncludeTest(FixtureTestCase):
    """Keep the managed include first in a writable SSH config."""

    def setUp(self):
        super().setUp()
        self.target = self.home / ".ssh/config"
        self.target.parent.mkdir()

    def test_include_is_global_and_unique(self):
        self.invoke("bash", SSH_INCLUDE, INCLUDE_PATH)
        self.assertEqual(self.target.read_text(), INCLUDE + "\n")
        self.assertEqual(self.target.stat().st_mode & 0o777, 0o600)
        self.target.write_text(
            f"Host example\n  {INCLUDE}\nMatch all\n{INCLUDE}\n"
            '  include "~/.ssh/config.d/nix.conf" # managed\n'
        )
        for _ in range(2):
            self.invoke("bash", SSH_INCLUDE, INCLUDE_PATH)
            self.assertEqual(
                self.target.read_text(), f"{INCLUDE}\nHost example\nMatch all\n"
            )

    def test_external_link_survives(self):
        other = self.home / "other"
        self.target.symlink_to(other)
        self.invoke("bash", SSH_INCLUDE, INCLUDE_PATH)
        self.assertFalse(other.exists())
        other.write_text("Host example\n")
        self.invoke("bash", SSH_INCLUDE, INCLUDE_PATH)
        self.assertTrue(self.target.is_symlink())
        self.assertEqual(other.read_text(), "Host example\n")

    def test_read_only_file_survives(self):
        self.target.write_text("Host example\n")
        self.target.chmod(0o400)
        result = self.invoke("bash", SSH_INCLUDE, INCLUDE_PATH)
        self.assertIn("externally managed", result.stderr)
        self.assertEqual(self.target.read_text(), "Host example\n")
        self.assertEqual(self.target.stat().st_mode & 0o777, 0o400)


class SshDirectoryTest(unittest.TestCase):
    """Run Home Manager's own link step on an empty and an older home."""

    def test_directory_mode_survives_replacing_the_old_link(self):
        result = subprocess.run(
            [
                "nix",
                "--extra-experimental-features",
                "nix-command flakes",
                "build",
                "--impure",
                "--no-link",
                "--print-build-logs",
                "--print-out-paths",
                "--file",
                ROOT / "test/ssh-directory.nix",
            ],
            check=False,
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        modes = Path(result.stdout.strip()).read_text()
        self.assertEqual(modes, "fresh 700\nupgraded 750\n")
