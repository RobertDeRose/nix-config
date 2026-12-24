"""Tests for bootstrap.sh and the harness helper that selects its source."""

from support import BOOTSTRAP, ROOT, FixtureTestCase


class BootstrapTest(FixtureTestCase):
    """Validate the platform and checkout before handing off to mise."""

    def _stub_handoff(self) -> None:
        """Stub the prerequisites so bootstrap ends by printing its checkout."""
        self.stub("xcode-select", "exit 0")
        self.stub("mise", "if [[ $1 == plugin ]]; then echo nix; else pwd; fi")

    def _checkout(self) -> None:
        """Make the fixture's home a CI checkout of fork/config on main."""
        self._stub_handoff()
        self.invoke("git", "init", "-q", "-b", "main")
        self.invoke(
            "git", "remote", "add", "origin", "https://github.com/Fork/Config.git"
        )
        self.commit()
        self.env |= {"GITHUB_WORKSPACE": str(self.home), "REPO": "Fork/Config"}

    def test_print_origin_formats(self):
        self.invoke("git", "init", "-q")
        for origin, expected in (
            ("https://github.com/Fork/Config.git/", "fork/config"),
            ("ssh://git@github.com/Fork/Config.git", "fork/config"),
            ("git@github.com:Fork/Config", "fork/config"),
            ("git@github.com:Fork/Config.git", "fork/config"),
            ("https://example.com/Fork/Config.git", ""),
        ):
            with self.subTest(origin=origin):
                self.invoke("git", "config", "remote.origin.url", origin)
                result = self.invoke("bash", BOOTSTRAP, "--print-origin")
                self.assertEqual(result.stdout, expected)

    def test_ci_requires_matching_checkout(self):
        self._checkout()
        self.invoke("git", "checkout", "--detach", "-q")
        result = self.invoke("bash", BOOTSTRAP, "example")
        self.assertEqual(result.stdout.splitlines()[-1], str(self.home))
        for name, env in (
            ("origin", {"REPO": "Wrong/Config"}),
            ("directory", {"GITHUB_WORKSPACE": str(self.home.parent)}),
        ):
            with self.subTest(mismatch=name):
                result = self.invoke("bash", BOOTSTRAP, "example", check=False, **env)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("CI checkout", result.stderr)

    def test_branch_override_requires_branch(self):
        self._checkout()
        result = self.invoke("bash", BOOTSTRAP, "example", BRANCH="main")
        self.assertEqual(result.stdout.splitlines()[-1], str(self.home))
        self.invoke("git", "checkout", "--detach", "-q")
        result = self.invoke("bash", BOOTSTRAP, "example", BRANCH="main", check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("requested branch", result.stderr)

    def test_existing_clone_must_match_repo(self):
        self._stub_handoff()
        clone = self.home / "clone"
        self.invoke("git", "init", "-q", clone)
        self.invoke(
            "git", "-C", clone, "remote", "add", "origin", "git@github.com:Fork/Config"
        )
        # Git resolves this directory to the matching clone that contains it.
        nested = clone / "nested"
        (nested / ".git").mkdir(parents=True)
        for repo, directory, accepted in (
            ("Fork/Config", clone, True),
            ("Wrong/Config", clone, False),
            ("Fork/Config", nested, False),
        ):
            with self.subTest(repo=repo, directory=directory.name):
                result = self.invoke(
                    "bash",
                    BOOTSTRAP,
                    "example",
                    check=False,
                    REPO=repo,
                    NIX_CONFIG_DIR=str(directory),
                )
                self.assertEqual(result.returncode, 0 if accepted else 1, result.stderr)
                if accepted:
                    self.assertEqual(result.stdout.splitlines()[-1], str(directory))
                else:
                    self.assertIn(f"not a checkout of {repo}", result.stderr)

    def test_platform_is_checked_before_setup(self):
        self.stub("uname", 'case "$1" in -s) echo "$OS" ;; -m) echo "$ARCH" ;; esac')
        self.stub("xcode-select", 'touch "$HOME/prerequisites"')
        self.stub("git", "if [[ $1 == clone ]]; then exit 73; fi; exit 1")
        for os_name, arch, supported in [
            ("Darwin", "arm64", True),
            ("Darwin", "x86_64", False),
            ("Linux", "aarch64", True),
            ("Linux", "x86_64", True),
            ("Linux", "riscv64", False),
        ]:
            with self.subTest(os=os_name, arch=arch):
                checkout = self.home / f"{arch}-{os_name}" / "repo"
                setup = self.home / "prerequisites"
                setup.unlink(missing_ok=True)
                result = self.invoke(
                    "bash",
                    BOOTSTRAP,
                    "example",
                    check=False,
                    OS=os_name,
                    ARCH=arch,
                    NIX_CONFIG_DIR=str(checkout),
                )
                self.assertEqual(result.returncode, 73 if supported else 1)
                self.assertEqual(checkout.parent.exists(), supported)
                self.assertEqual(setup.exists(), supported and os_name == "Darwin")
                if not supported:
                    self.assertIn("Unsupported platform", result.stderr)

    def test_missing_command_line_tools_is_explained(self):
        self.stub("uname", "if [[ $1 == -s ]]; then echo Darwin; else echo arm64; fi")
        self.stub("xcode-select", "exit 2")
        self.stub("softwareupdate", "echo 'No new software available.'")
        # The marker file lives outside the fixture, so leave the real one alone.
        for name in ("touch", "rm"):
            self.stub(name, "exit 0")
        result = self.invoke("bash", BOOTSTRAP, "example", check=False)
        self.assertEqual(result.returncode, 1)
        self.assertIn("xcode-select --install", result.stderr)
        self.assertNotIn("ERROR", result.stdout)


class BootstrapSourceTest(FixtureTestCase):
    """Select the pushed branch that the disposable guests download."""

    def setUp(self):
        super().setUp()
        (self.home / "bootstrap.sh").symlink_to(BOOTSTRAP)
        self.invoke("git", "init", "-q", "-b", "feature/mac")
        self.invoke("git", "remote", "add", "origin", "git@github.com:Fork/Config")
        self.commit()

    def _resolve(self, check: bool = True):
        """Resolve the source and print it as "REPO BRANCH".

        Args:
            check: Whether a failure to resolve is an error.

        Returns:
            The finished process.
        """
        return self.invoke(
            "bash",
            "-euc",
            'source "$1"; resolve_bootstrap_source; echo "$REPO $BRANCH"',
            "_",
            ROOT / "test/bootstrap-source.sh",
            check=check,
        )

    def _push(self) -> None:
        """Record the current commit as pushed to the origin branch."""
        self.invoke("git", "update-ref", "refs/remotes/origin/feature/mac", "HEAD")

    def test_pushed_branch(self):
        self._push()
        result = self._resolve()
        self.assertEqual(result.stdout, "fork/config feature/mac\n")
        self.assertEqual(result.stderr, "")
        self.commit()
        result = self._resolve()
        self.assertEqual(result.stdout, "fork/config feature/mac\n")
        self.assertIn("commits not pushed", result.stderr)

    def test_unusable_source_is_an_error(self):
        self._push()
        for message, *command in (
            ("GitHub origin", "remote", "set-url", "origin", "https://example.com/x"),
            ("does not exist yet", "checkout", "-qb", "unpushed"),
            ("break URL", "checkout", "-qb", "feature#1"),
            ("named branch", "checkout", "-q", "--detach"),
        ):
            with self.subTest(message=message):
                self.invoke("git", *command)
                result = self._resolve(check=False)
                self.assertEqual(result.returncode, 1)
                self.assertIn(message, result.stderr)
                self.assertEqual(result.stdout, "")
                self.invoke("git", "checkout", "-q", "feature/mac")
                self.invoke(
                    "git", "remote", "set-url", "origin", "git@github.com:Fork/Config"
                )
