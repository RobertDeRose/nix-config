"""Tests for the root script that registers Apple Container's plugins."""

import shutil
import subprocess
import sys
import unittest

from support import ROOT, FixtureTestCase

SCRIPT = ROOT / "modules/darwin/container-plugins.sh"
NAME = "container-krun-runtime"
HELPER_FILES = (
    "bin/container-krun-vmm-helper",
    "lib/libkrun.dylib",
    "lib/libkrun.provenance",
)

# Functions replace commands here because the script resets PATH. The system
# locations move into the fixture, and only the ownership changes are dropped.
UNPRIVILEGED = r"""
source "$1"; shift
trusted="$HOME/system/trusted"
sudoers="$HOME/system/sudoers.d/krun"
sudo() {
  [[ $1 == --user=tester && $2 == -- ]] || return 97
  shift 2
  echo "$*" >> "$HOME/as-user"
  "$@"
}
chown() { :; }
install() {
  local args=()
  while (($#)); do
    case $1 in
      -o | -g) shift 2 ;;
      *) args+=("$1"); shift ;;
    esac
  done
  command install "${args[@]}"
}
"""

# The fixture belongs to the test user, so the real check always rejects it and
# stat has to report the ownership that install was asked for.
TRUSTING = r"""
check_privileged_path() { echo "$1" >> "$HOME/checked"; }
stat() { echo "${owner:-0:0} $(command stat -f %Mp%Lp "$3")"; }
"""


@unittest.skipUnless(sys.platform == "darwin", "uses the macOS stat, ls and chmod")
class ContainerPluginsTest(FixtureTestCase):
    """Register the plugins under a disposable Homebrew prefix."""

    def setUp(self):
        super().setUp()
        self.prefix = self.home / "brew"
        self.plugins = self.prefix / "libexec/container-plugins"
        self.trusted = self.home / "system/trusted"
        self.sudoers = self.home / "system/sudoers.d/krun"
        self.package = self.prefix / f"opt/{NAME}/libexec"
        self.compose = self.prefix / "opt/container-compose-plugin/libexec"

        self.own_plugins = self.prefix / "opt/container/libexec/container"
        self.own_plugins.mkdir(parents=True)
        for path in ("bin", "lib", "share", "cli"):
            (self.package / path).mkdir(parents=True)
        for path in (f".{NAME}", "config.toml", f"bin/{NAME}", *HELPER_FILES):
            (self.package / path).write_text(f"{path} v1")
        self.stub(
            f"{self.package}/cli/{NAME}-setup",
            f"""[[ $* == "--prefix $HOME/brew --no-network" ]]
cd "$(dirname "$0")/.."
target="$HOME/brew/libexec/container-plugins/{NAME}"
rm -rf "$target"
mkdir -p "$target"
cp -R .{NAME} config.toml bin lib share "$target/\"""",
        )
        (self.compose / "bin").mkdir(parents=True)
        self.stub(f"{self.compose}/bin/compose", "")

    def _run(
        self, *extra: str, user: str = "tester"
    ) -> subprocess.CompletedProcess[str]:
        """Run the script's main function without root.

        Args:
            *extra: Shell code to run before main, such as further overrides.
            user: User to register the plugins for.

        Returns:
            The finished process.
        """
        return self.invoke(
            "bash",
            "-c",
            "\n".join([UNPRIVILEGED, *extra, 'main "$@"']),
            "_",
            SCRIPT,
            self.prefix,
            user,
            check=False,
        )

    def _check_path(self, path: str, *extra: str) -> subprocess.CompletedProcess[str]:
        """Run the real path check.

        Args:
            path: Path to check.
            *extra: Shell code to run first.

        Returns:
            The finished process.
        """
        return self.invoke(
            "bash",
            "-c",
            "\n".join(['source "$1"', *extra, 'check_privileged_path "$2"']),
            "_",
            SCRIPT,
            path,
            check=False,
        )

    def test_install_then_no_op_then_upgrade(self):
        result = self._run(TRUSTING)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("restart Apple Container", result.stderr)
        self.assertEqual(
            (self.prefix / "libexec/container").readlink(), self.own_plugins
        )
        self.assertEqual((self.plugins / "compose").readlink(), self.compose)
        self.assertTrue((self.plugins / NAME / "config.toml").is_file())
        self.assertEqual(
            (self.home / "checked").read_text().splitlines(),
            [*(f"{self.trusted}/{item}" for item in HELPER_FILES), str(self.sudoers)],
        )
        for item, mode in zip(HELPER_FILES, (0o755, 0o644, 0o644), strict=True):
            installed = self.trusted / item
            self.assertEqual(installed.read_text(), f"{item} v1")
            self.assertEqual(installed.stat().st_mode & 0o777, mode)
        self.assertEqual(
            self.sudoers.read_text(),
            "tester ALL=(root) NOPASSWD: NOSETENV: "
            f"{self.trusted}/bin/container-krun-vmm-helper *\n",
        )
        self.assertEqual(self.sudoers.stat().st_mode & 0o777, 0o440)
        self.assertEqual(list(self.trusted.glob(".install.*")), [])

        (self.home / "as-user").unlink()
        result = self._run(TRUSTING)
        self.assertEqual((result.returncode, result.stderr), (0, ""))
        self.assertFalse((self.home / "as-user").exists())

        (self.package / HELPER_FILES[1]).write_text("v2")
        self.assertEqual(self._run(TRUSTING).returncode, 0)
        self.assertEqual((self.trusted / HELPER_FILES[1]).read_text(), "v2")
        self.assertEqual((self.plugins / NAME / HELPER_FILES[1]).read_text(), "v2")

    def test_nothing_without_container(self):
        shutil.rmtree(self.prefix / "opt/container")
        result = self._run(TRUSTING)
        self.assertEqual((result.returncode, result.stderr), (0, ""))
        self.assertFalse(self.plugins.exists())
        self.assertFalse(self.trusted.exists())

    def test_only_a_broken_link_to_own_plugins_is_replaced(self):
        link = self.prefix / "libexec/container"
        link.parent.mkdir()
        for target, expected in [
            (self.prefix / "missing", self.own_plugins),
            (self.compose, self.compose),
        ]:
            with self.subTest(target=target):
                link.unlink(missing_ok=True)
                link.symlink_to(target)
                self.assertEqual(self._run(TRUSTING).returncode, 0)
                self.assertEqual(link.readlink(), expected)

    def test_existing_compose_entry_is_kept(self):
        self.plugins.mkdir(parents=True)
        (self.plugins / "compose").symlink_to("/nonexistent")
        self.assertEqual(self._run(TRUSTING).returncode, 0)
        self.assertEqual(str((self.plugins / "compose").readlink()), "/nonexistent")

    def test_link_failures_do_not_stop_krun(self):
        result = self._run(TRUSTING, "ln() { return 1; }")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("own plugins failed", result.stderr)
        self.assertIn("compose plugin registration failed", result.stderr)
        self.assertTrue(self.sudoers.exists())
        self.assertTrue((self.plugins / NAME).is_dir())

    def test_krun_rejections_change_nothing(self):
        remove_libraries = f'rm "$HOME/brew/opt/{NAME}/libexec/lib/"*'
        for reason, user, extra in [
            ("untrusted privileged path", "tester", ""),
            ("unsupported sudoers user name", "a b", TRUSTING),
            ("unsupported sudoers user name", "ALL", TRUSTING),
            ("is missing", "tester", TRUSTING + remove_libraries),
        ]:
            with self.subTest(reason=reason, user=user):
                result = self._run(extra, user=user)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(reason, result.stderr)
                self.assertFalse(self.trusted.exists())
                self.assertFalse(self.sudoers.exists())
                self.assertFalse((self.plugins / NAME).exists())

    def test_failed_upgrade_changes_no_live_file(self):
        self.assertEqual(self._run(TRUSTING).returncode, 0)
        for item in HELPER_FILES:
            (self.package / item).write_text("v2")
        unreadable = f'chmod 0 "$HOME/brew/opt/{NAME}/libexec/{HELPER_FILES[-1]}"'
        # The new user makes the sudoers rule differ too.
        for extra in ("visudo() { return 1; }", unreadable):
            with self.subTest(extra=extra):
                result = self._run(TRUSTING, extra, user="other")
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(list(self.trusted.glob(".install.*")), [])
                self.assertTrue(self.sudoers.read_text().startswith("tester "))
                for item in HELPER_FILES:
                    for directory in (self.trusted, self.plugins / NAME):
                        self.assertEqual((directory / item).read_text(), f"{item} v1")

    def test_wrong_mode_or_owner_is_out_of_date(self):
        self.assertEqual(self._run(TRUSTING).returncode, 0)
        installed = [self.trusted / item for item in HELPER_FILES] + [self.sudoers]
        for path in installed:
            with self.subTest(path=path):
                mode = path.stat().st_mode
                path.chmod(0o600)
                self.assertIn("network helper", self._run(TRUSTING).stderr)
                self.assertEqual(path.stat().st_mode, mode)
        for owner in ("502:0", "0:20"):
            with self.subTest(owner=owner):
                result = self._run(TRUSTING, f"owner={owner}")
                self.assertIn("network helper", result.stderr)
        self.assertEqual(self._run(TRUSTING).stderr, "")

    def test_privileged_path_components(self):
        for path in ("/private/etc/sudoers", "/private/etc/no-such-dir/file"):
            with self.subTest(path=path):
                result = self._check_path(path)
                self.assertEqual((result.returncode, result.stderr), (0, ""))
        # A file that is not root's is replaced, so only its directories matter.
        other_file = (
            "stat() { [[ $3 == */sudoers ]] && set -- -f '502 666 Regular File' /;"
            ' command stat "$@"; }'
        )
        result = self._check_path("/private/etc/sudoers", other_file)
        self.assertEqual((result.returncode, result.stderr), (0, ""))
        for path, reason in {
            "/etc/sudoers": "untrusted privileged path: /etc\n",
            "/private/tmp/file": "untrusted privileged path: /private/tmp\n",
            "/private/etc": "unexpected file type in privileged path: /private/etc\n",
            "/private/etc/sudoers/x": "unexpected file type in privileged path: "
            "/private/etc/sudoers\n",
        }.items():
            with self.subTest(path=path):
                result = self._check_path(path)
                self.assertEqual((result.returncode, result.stderr), (1, reason))

    def test_privileged_path_acl(self):
        root_owned = 'stat() { [[ -d $3 ]] && echo "0 755 Directory" || echo "0 644 Regular File"; }'
        target = self.home / "helper"
        target.write_text("")
        self.assertEqual(self._check_path(str(target), root_owned).returncode, 0)
        self.invoke("/bin/chmod", "+a", "everyone deny write", target)
        self.assertEqual(self._check_path(str(target), root_owned).returncode, 0)
        self.invoke("/bin/chmod", "+a", "everyone allow write", target)
        result = self._check_path(str(target), root_owned)
        self.assertEqual(result.returncode, 1)
        self.assertIn(f"ACL grant on privileged path: {target}", result.stderr)


if __name__ == "__main__":
    unittest.main()
