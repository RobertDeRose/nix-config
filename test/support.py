"""Shared fixture for regression tests using disposable homes and checkouts."""

import os
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BOOTSTRAP = ROOT / "bootstrap.sh"

# This only bounds a hang. No test depends on a command taking this long.
TIMEOUT = 60


def zsh_function(path: Path, name: str) -> tuple[str | Path, ...]:
    """Build a command that sources a Zsh file and calls a function from it.

    Args:
        path: Zsh file defining the function.
        name: Function to call.

    Returns:
        Command prefix. Append the function's arguments before running it.
    """
    return ("zsh", "-fc", f'source "$1"; shift; {name} "$@"', "_", path)


class FixtureTestCase(unittest.TestCase):
    """Run real scripts with a temporary home and stubbed system commands.

    Attributes:
        home: Temporary directory used as HOME, the working directory and the
            first PATH entry.
        env: Complete environment for commands. The caller's is not inherited.
    """

    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.home = Path(directory.name).resolve()
        self.env = {
            "HOME": str(self.home),
            "PATH": f"{self.home}:{os.environ['PATH']}",
            "GIT_CONFIG_NOSYSTEM": "1",
            "CI": "true",
        }

    def invoke(
        self, *args: str | Path, check: bool = True, **env: str
    ) -> subprocess.CompletedProcess[str]:
        """Run a command in the fixture and capture its output.

        Args:
            *args: Command and its arguments.
            check: Whether a non-zero exit status is an error.
            **env: Environment variables to add for this command.

        Returns:
            The finished process, with text stdout and stderr.

        Raises:
            subprocess.CalledProcessError: The command failed and check is set.
            subprocess.TimeoutExpired: The command hung.
        """
        return subprocess.run(
            args,
            cwd=self.home,
            env=self.env | env,
            check=check,
            # Bash can take a socket here for a remote login and ignore BASH_ENV.
            stdin=subprocess.DEVNULL,
            text=True,
            capture_output=True,
            timeout=TIMEOUT,
        )

    def stub(self, name: str, body: str) -> None:
        """Put a Bash script ahead of the real command in the fixture's PATH.

        Args:
            name: Command name, or a path relative to the fixture's home.
            body: Script body. It runs with errexit and nounset.
        """
        command = self.home / name
        command.write_text("#!/bin/bash\nset -eu\n" + body + "\n")
        command.chmod(0o755)

    def commit(self) -> None:
        """Create an empty commit in the repository at the fixture's home."""
        self.invoke(
            "git",
            "-c",
            "user.name=Tester",
            "-c",
            "user.email=tester@localhost",
            "commit",
            "--allow-empty",
            "-qm",
            "Fixture",
        )
