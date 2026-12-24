"""Tests for the mise tasks and the scripts they share."""

import fcntl
import json
import os
import pty
import re
import shutil
import subprocess
import termios
from pathlib import Path

from support import BOOTSTRAP, ROOT, TIMEOUT, FixtureTestCase

# macOS runs the scripts with its own Bash 3.2 until Nix provides a newer one.
SYSTEM_BASH = "/bin/bash"

# The start of an absolute path that the scripts read or change on a machine.
SYSTEM_PATH = re.compile(
    r"(?<![\w./*])/(?=(?:nix|etc/(?:nix|hostname|timezone|default/locale)"
    r"|run/current-system|usr/local/bin)\b)"
)

# Options that limit system-manager to the caches a stubbed "nix config show" prints.
CACHE_OPTIONS = (
    "<--nix-option><substituters><local substituters>"
    "<--nix-option><trusted-public-keys><local trusted-public-keys>"
)

# Stubs that report which account a command was switched to.
SUDO = """if [[ $1 == -u ]]; then export SWITCHED="sudo $2"; shift 2; fi
exec "$@\""""
RUNUSER = """[[ $1 == -u && $3 == -- ]]
export SWITCHED="runuser $2"; shift 3
exec "$@\""""


class TaskTestCase(FixtureTestCase):
    """Run the scripts from a repository at the fixture's home.

    The repository holds copies of the scripts and tasks. Their paths matching
    SYSTEM_PATH point into the fixture instead.

    Attributes:
        root: Directory that stands in for / in those paths.
    """

    def setUp(self):
        super().setUp()
        self.invoke("git", "init", "-q")
        self.root = self.home / "root"
        self.root.mkdir()
        for directory in ("scripts", "mise-tasks", "modules/common"):
            shutil.copytree(ROOT / directory, self.home / directory)
        for directory in ("scripts", "mise-tasks"):
            for script in (self.home / directory).rglob("*"):
                if script.is_file():
                    text = SYSTEM_PATH.sub(f"{self.root}/", script.read_text())
                    script.write_text(text)
        shutil.copy(BOOTSTRAP, self.home)

    def run_task(
        self, name: str, check: bool = True, **env: str
    ) -> subprocess.CompletedProcess[str]:
        """Run a file task directly, without mise or its dependencies.

        Args:
            name: Task name.
            check: Whether a non-zero exit status is an error.
            **env: Environment variables, including mise's usage_* arguments.

        Returns:
            The finished process.
        """
        task = self.home / "mise-tasks" / name.replace(":", "/")
        return self.invoke(SYSTEM_BASH, task, check=check, **env)

    def run_library(
        self, code: str, *args: str, check: bool = True, **env: str
    ) -> subprocess.CompletedProcess[str]:
        """Run code that uses the shared shell library.

        Args:
            code: Bash code.
            *args: Positional parameters for the code.
            check: Whether a non-zero exit status is an error.
            **env: Environment variables.

        Returns:
            The finished process.
        """
        code = f"set -euo pipefail; source scripts/lib.sh; {code}"
        return self.invoke(SYSTEM_BASH, "-c", code, "_", *args, check=check, **env)

    def system_file(self, path: str, text: str = "") -> Path:
        """Create a file under the fixture's system root.

        Args:
            path: Path relative to /.
            text: File contents.

        Returns:
            The file in the fixture.
        """
        file = self.root / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(text)
        return file

    def skip_waits(self, seconds: int = 30) -> None:
        """Make sleep move Bash's clock forward at once and log to "waits".

        Args:
            seconds: Time that each sleep appears to take.
        """
        clock = self.home / "clock"
        clock.write_text(
            f'sleep() {{ echo >> "$HOME/waits"; SECONDS=$((SECONDS + {seconds})); }}\n'
        )
        self.env["BASH_ENV"] = str(clock)

    def stub_command(self, path: str, body: str) -> None:
        """Stub a command in a directory that might not exist yet.

        Args:
            path: Path relative to the fixture's home.
            body: Script body.
        """
        (self.home / path).parent.mkdir(parents=True, exist_ok=True)
        self.stub(path, body)


class LibraryTest(TaskTestCase):
    """Validate names and edit Nix settings."""

    def test_cache_settings_match_json(self):
        cache = json.loads((ROOT / "modules/common/cache.json").read_text())
        expected = [
            "extra-substituters = " + " ".join(cache["substituters"]),
            "extra-trusted-public-keys = " + " ".join(cache["trustedPublicKeys"]),
        ]
        result = self.run_library("cache_nix_conf")
        self.assertEqual(result.stdout.splitlines(), expected)

    def test_unreadable_cache_settings_are_an_error(self):
        (self.home / "modules/common/cache.json").write_text("{}\n")
        result = self.run_library("cache_nix_conf", check=False)
        self.assertEqual((result.returncode, result.stdout), (1, ""))
        self.assertIn("cache.json", result.stderr)

    def test_usernames(self):
        for os_name, user, valid in [
            ("linux", "tester_1-a", True),
            ("linux", "First.Last", False),
            ("linux", "tester\nother", False),
            ("linux", "", False),
            ("linux", "root", False),
            ("darwin", "First.Last", True),
            ("darwin", "1user", False),
            ("darwin", "root", False),
        ]:
            with self.subTest(os=os_name, user=user):
                result = self.run_library(
                    'validate_username "$@"', os_name, user, check=False
                )
                self.assertEqual(result.returncode == 0, valid, result.stderr)

    def test_github_usernames(self):
        for user, valid in [
            ("a", True),
            ("Some-User1", True),
            ("a" * 39, True),
            ("a" * 40, False),
            ("-user", False),
            ("user-", False),
            ("some_user", False),
            ("", False),
        ]:
            with self.subTest(user=user):
                result = self.run_library(
                    'validate_github_username "$1"', user, check=False
                )
                self.assertEqual(result.returncode == 0, valid, result.stderr)

    def test_quoted_text_survives_a_shell(self):
        text = 'it\'s "$HOME" `id` \\ *\nnext line'
        quoted = self.run_library('shell_quote "$1"', text).stdout
        result = self.invoke("sh", "-c", f"printf %s {quoted}")
        self.assertEqual(result.stdout, text)

    def test_trusted_users(self):
        self.stub("id", "echo 1000")
        self.stub("sudo", 'exec "$@"')
        added = "extra-trusted-users = tester\n"
        for before, after in [
            (None, added),
            ("a = b\n", f"a = b\n{added}"),
            ("a = b", f"a = b\n{added}"),
            ("trusted-users = root tester\n", None),
            ("extra-trusted-users = tester # admins\n", None),
            (
                "trusted-users = root tester2\n",
                f"trusted-users = root tester2\n{added}",
            ),
            (
                "extra-trusted-users = root # not tester\na = b\n",
                f"extra-trusted-users = root # not tester\na = b\n{added}",
            ),
            (
                "extra-trusted-users = tester\ntrusted-users = root\n",
                f"extra-trusted-users = tester\ntrusted-users = root\n{added}",
            ),
        ]:
            with self.subTest(before=before):
                conf = self.root / "etc/nix/nix.conf"
                conf.unlink(missing_ok=True)
                if before is not None:
                    self.system_file("etc/nix/nix.conf", before)
                for _ in range(2):
                    self.run_library('trust_nix_user "$1"', "tester")
                    self.assertEqual(conf.read_text(), after or before)

    def test_missing_nix_is_not_a_working_daemon(self):
        self.skip_waits()
        # Hide any Nix this machine has.
        self.env["PATH"] = "/usr/bin:/bin"
        result = self.run_library("wait_for_nix_daemon", check=False)
        self.assertEqual(result.returncode, 1)
        self.assertIn("No such file", result.stderr)

    def test_restart_waits_until_the_daemon_answers(self):
        self.skip_waits(seconds=10)
        self.stub("id", "echo 0")
        self.stub("systemctl", 'exit "$RESTART"')
        self.stub("launchctl", 'exit "$RESTART"')
        self.stub(
            "nix",
            """[[ $* == *" store ping --store daemon" ]]
if (($(wc -l < "$HOME/waits") < READY)); then echo refused >&2; exit 1; fi""",
        )
        for os_name in ("Linux", "Darwin"):
            self.stub("uname", f"echo {os_name}")
            for restart, ready, status, waits in [
                (0, 0, 0, 0),
                (0, 2, 0, 2),
                (0, 99, 1, 3),
                (5, 0, 5, 0),
            ]:
                with self.subTest(os=os_name, restart=restart, ready=ready):
                    (self.home / "waits").write_text("")
                    result = self.run_library(
                        "restart_nix_daemon",
                        check=False,
                        RESTART=str(restart),
                        READY=str(ready),
                    )
                    self.assertEqual(result.returncode, status)
                    self.assertEqual((self.home / "waits").read_text(), "\n" * waits)
                    self.assertEqual("refused" in result.stderr, status == 1)


class TrustTest(TaskTestCase):
    """Trust the current user on a machine that install-nix did not set up."""

    def setUp(self):
        super().setUp()
        self.env["CI"] = "false"
        self.conf = self.root / "etc/nix/nix.conf"
        self.stub("whoami", "echo tester")
        self.stub("uname", "echo Linux")
        self.stub("sudo", 'exec "$@"')
        self.stub("systemctl", 'echo "$*" >> "$HOME/restarts"; exit "${RESTART:-0}"')
        self.stub("nix", "exit 0")

    def test_retry_restarts_the_daemon(self):
        self.system_file("etc/nix/nix.conf", "a = b\n")
        failed = self.run_task("nix:trust", check=False, RESTART="5")
        self.assertEqual(failed.returncode, 5)
        self.run_task("nix:trust")
        self.assertEqual(self.conf.read_text(), "a = b\nextra-trusted-users = tester\n")
        restarts = (self.home / "restarts").read_text().splitlines()
        self.assertEqual(restarts, ["restart nix-daemon.service"] * 2)

    def test_managed_custom_settings_are_left_alone(self):
        managed = self.home / "store.conf"
        managed.write_text("extra-trusted-users = root\n")
        self.system_file("etc/nix/nix.conf", "!include nix.custom.conf\n")
        (self.root / "etc/nix/nix.custom.conf").symlink_to(managed)
        self.run_task("nix:trust")
        self.assertEqual(managed.read_text(), "extra-trusted-users = root\n")
        self.assertIn("extra-trusted-users = tester\n", self.conf.read_text())

    def test_managed_settings_are_refused(self):
        managed = self.home / "store.conf"
        managed.write_text("trusted-users = root\n")
        self.conf.parent.mkdir(parents=True)
        self.conf.symlink_to(managed)
        for darwin in (False, True):
            with self.subTest(darwin=darwin):
                if darwin:
                    self.system_file("run/current-system/darwin-version")
                result = self.run_task("nix:trust", check=False)
                self.assertEqual(result.returncode, 1)
                self.assertIn("managed", result.stderr)
                self.assertEqual(managed.read_text(), "trusted-users = root\n")
                self.assertFalse((self.home / "restarts").exists())


class AddHostTest(TaskTestCase):
    """Scaffold hosts from the templates."""

    def setUp(self):
        super().setUp()
        shutil.copytree(ROOT / "templates", self.home / "templates")

    def _add_host(
        self, os_name: str, terminal: str | None = None, **env: str
    ) -> tuple[subprocess.CompletedProcess[str], str | None]:
        """Scaffold a host outside CI in a checkout owned by "owner".

        Args:
            os_name: OS class of the host.
            terminal: Text typed at the terminal, or None to run without one.
            **env: Environment variables.

        Returns:
            The finished process, and the GitHub username of the host if it
            was created.
        """
        self.invoke("git", "init", "-q", "-b", "main", "checkout")
        checkout = self.home / "checkout"
        for name in ("scripts", "mise-tasks", "templates", "bootstrap.sh"):
            (checkout / name).symlink_to(self.home / name)
        env = {
            **self.env,
            "CI": "false",
            "usage_hostname": "sample",
            "usage_os": os_name,
            "usage_arch": "aarch64",
            "usage_user": "tester",
            "usage_fullname": "Tester",
            "usage_email": "tester@localhost",
            **env,
        }
        script = """git remote add origin https://github.com/owner/config
git -c user.name=T -c user.email=t@localhost commit --allow-empty -qm Fixture
exec "$BASH" mise-tasks/add-host"""
        keyboard, tty = pty.openpty()
        # macOS blocks the last close of a terminal until its echo is read.
        settings = termios.tcgetattr(tty)
        settings[3] &= ~termios.ECHO
        termios.tcsetattr(tty, termios.TCSANOW, settings)
        os.write(keyboard, (terminal or "").encode())
        result = subprocess.run(
            [SYSTEM_BASH, "-ec", script],
            check=False,
            cwd=checkout,
            env=env,
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            timeout=TIMEOUT,
            # A new session has no terminal until one is attached.
            start_new_session=True,
            preexec_fn=lambda: (
                terminal is None or fcntl.ioctl(tty, termios.TIOCSCTTY, 0)
            ),
        )
        os.close(keyboard)
        os.close(tty)
        folder = "hosts" if os_name == "darwin" else "systems"
        user_nix = checkout / folder / f"aarch64-{os_name}" / "sample/user.nix"
        github = None
        if user_nix.exists():
            github = re.search('githubUsername = "(.*)"', user_nix.read_text())[1]
        shutil.rmtree(checkout)
        return result, github

    def test_linux_host_confirms_the_github_username(self):
        for terminal, env, expected in [
            (None, {}, None),
            (None, {"usage_github": "someone"}, "someone"),
            ("\n", {}, "owner"),
            ("someone\n", {}, "someone"),
            ("not valid\n", {}, None),
        ]:
            with self.subTest(terminal=terminal, env=env):
                result, github = self._add_host("linux", terminal, **env)
                self.assertEqual(github, expected, result.stderr)
                self.assertEqual(result.returncode == 0, expected is not None)

    def test_github_username_without_a_question(self):
        self.assertEqual(self._add_host("darwin")[1], "owner")
        self.invoke("git", "config", "--global", "github.user", "configured")
        self.assertEqual(self._add_host("linux")[1], "configured")

    def test_ci_uses_the_repository_owner(self):
        self.invoke("git", "remote", "add", "origin", "git@github.com:owner/config")
        self.run_task(
            "add-host",
            usage_hostname="sample",
            usage_os="linux",
            usage_arch="x86_64",
            usage_user="tester",
        )
        user_nix = self.home / "systems/x86_64-linux/sample/user.nix"
        self.assertIn('githubUsername = "owner"', user_nix.read_text())

    def test_linux_hostnames_are_unique_across_architectures(self):
        def add(name: str, arch: str) -> subprocess.CompletedProcess[str]:
            return self.run_task(
                "add-host",
                check=False,
                usage_hostname=name,
                usage_os="linux",
                usage_arch=arch,
                usage_user="tester",
                usage_github="tester",
            )

        self.assertEqual(add("sample", "aarch64").returncode, 0)
        result = add("sample", "x86_64")
        self.assertEqual(result.returncode, 1)
        self.assertIn("exists in systems/aarch64-linux/sample.", result.stderr)
        self.assertFalse((self.home / "systems/x86_64-linux").exists())
        self.assertEqual(add("other", "x86_64").returncode, 0)

        # A committed host is still left alone.
        self.invoke("git", "add", "systems")
        self.commit()
        result = add("sample", "aarch64")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("leaving it unchanged", result.stdout)

    def test_linux_hostname_on_its_host_branch_is_taken(self):
        self.commit()
        env = {
            "CI": "false",
            "usage_hostname": "sample",
            "usage_os": "linux",
            "usage_user": "tester",
            "usage_fullname": "Tester",
            "usage_email": "tester@localhost",
            "usage_github": "tester",
        }
        self.run_task("add-host", usage_arch="aarch64", **env)
        self.invoke("git", "checkout", "-q", "-")
        self.assertFalse((self.home / "systems").exists())
        result = self.run_task("add-host", check=False, usage_arch="x86_64", **env)
        self.assertEqual(result.returncode, 1)
        self.assertIn("exists in systems/aarch64-linux/sample.", result.stderr)
        self.assertFalse((self.home / "systems/x86_64-linux").exists())

        # A name that the current commit takes is refused before any advice to
        # merge it into the host branch.
        self.invoke("git", "branch", "-m", "taken")
        self.commit()
        self.invoke("git", "branch", "host/sample", "HEAD~2")
        result = self.run_task("add-host", check=False, usage_arch="x86_64", **env)
        self.assertEqual(result.returncode, 1)
        self.assertIn("exists in systems/aarch64-linux/sample.", result.stderr)
        self.assertNotIn("merge", result.stderr)

    def test_existing_host_branch_must_contain_the_current_commit(self):
        def git(*args: str) -> str:
            return self.invoke("git", *args).stdout.strip()

        def add(user: str) -> subprocess.CompletedProcess[str]:
            return self.run_task(
                "add-host",
                check=False,
                CI="false",
                usage_hostname="sample",
                usage_os="darwin",
                usage_arch="aarch64",
                usage_user=user,
                usage_fullname="Tester",
                usage_email="tester@localhost",
                usage_github="tester",
            )

        git("checkout", "-q", "-b", "main")
        self.commit()
        self.assertEqual(add("first").returncode, 0)
        host_commit = git("rev-parse", "HEAD")

        # The host is only committed on its own branch, which is up to date.
        git("checkout", "-q", "main")
        result = add("second")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("leaving it unchanged", result.stdout)
        self.assertEqual(git("rev-parse", "HEAD"), host_commit)

        git("checkout", "-q", "main")
        self.commit()
        result = add("second")
        self.assertEqual(result.returncode, 1)
        self.assertIn("does not contain the current commit", result.stderr)
        self.assertEqual(git("branch", "--show-current"), "main")
        self.assertEqual(git("rev-parse", "host/sample"), host_commit)

        # Both suggested ways out work.
        git("checkout", "-q", "-b", "copy", "host/sample")
        commands = re.findall(r"(?:run|with): (git .*)", result.stderr)
        self.assertEqual(len(commands), 2, result.stderr)
        for command in commands:
            with self.subTest(command=command):
                git("checkout", "-q", "main")
                git("branch", "-f", "host/sample", "copy")
                self.invoke(
                    "sh",
                    "-ec",
                    command,
                    GIT_AUTHOR_NAME="T",
                    GIT_AUTHOR_EMAIL="t@localhost",
                    GIT_COMMITTER_NAME="T",
                    GIT_COMMITTER_EMAIL="t@localhost",
                )
                self.assertEqual(git("branch", "--show-current"), "main")
                self.assertEqual(add("second").returncode, 0)
                self.assertEqual(git("branch", "--show-current"), "host/sample")
                user = "first" if "merge" in command else "second"
                user_nix = self.home / "hosts/aarch64-darwin/sample/user.nix"
                self.assertIn(f'username = "{user}"', user_nix.read_text())

    def test_host_platforms(self):
        for os_name, arch, allowed in [
            ("darwin", "aarch64", True),
            ("darwin", "x86_64", False),
            ("linux", "aarch64", True),
            ("linux", "x86_64", True),
            ("linux", "riscv64", False),
        ]:
            with self.subTest(os=os_name, arch=arch):
                name = f"sample-{arch.replace('_', '-')}"
                result = self.run_task(
                    "add-host",
                    check=False,
                    usage_hostname=name,
                    usage_os=os_name,
                    usage_arch=arch,
                    usage_user="tester",
                    usage_github="tester",
                )
                folder = "hosts" if os_name == "darwin" else "systems"
                target = self.home / folder / f"{arch}-{os_name}" / name
                self.assertEqual(result.returncode == 0, allowed, result.stderr)
                self.assertEqual(target.exists(), allowed)


class InstallNixTest(TaskTestCase):
    """Install Nix before anything else is available."""

    def setUp(self):
        super().setUp()
        self.stub("whoami", "echo tester")
        self.stub("jq", "exit 99")
        self.skip_waits()
        self.stub("uname", "[[ $1 == -m ]] && echo x86_64 || echo Linux")
        self.stub("sudo", 'exec "$@"')
        self.stub("systemctl", 'echo "$*" >> "$HOME/restarts"')
        self.stub("nix", "echo nix 1.0")
        self.stub("curl", 'echo \'printf "%s\\n" "$NIX_INSTALLER_EXTRA_CONF" > conf\'')
        self.system_file("nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh")

    def test_installer_settings(self):
        self.run_task("install-nix")
        lines = (self.home / "conf").read_text().splitlines()
        self.assertEqual(lines[0], "trusted-users = root tester")
        self.assertRegex(lines[1], "^extra-substituters = https://")
        self.assertRegex(lines[2], "^extra-trusted-public-keys = cache.nixos.org-1:")
        self.assertEqual(len(lines), 3)

    def test_missing_daemon_is_an_error(self):
        self.stub("nix", "echo refused >&2; exit 1")
        result = self.run_task("install-nix", check=False)
        self.assertEqual(result.returncode, 1)
        self.assertIn("refused", result.stderr)

    def test_stuck_daemon_is_restarted(self):
        self.system_file("nix/receipt.json")
        # The first ping never gets a reply. Only one, because it takes real time.
        self.stub(
            "nix",
            """[[ ! -e "$HOME/restarts" ]] || exit 0
[[ ! -e "$HOME/stuck" ]] || exit 1
touch "$HOME/stuck"
exec sleep 300""",
        )
        self.assertIn("skipping", self.run_task("install-nix").stdout)
        self.assertTrue((self.home / "stuck").exists())

    def test_existing_installation_must_work(self):
        self.system_file("nix/receipt.json")
        self.assertIn("skipping", self.run_task("install-nix").stdout)
        self.assertFalse((self.home / "restarts").exists())
        self.stub("nix", '[[ -e "$HOME/restarts" ]]')
        self.assertIn("skipping", self.run_task("install-nix").stdout)

        profile = self.root / "nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh"
        for problem, message in [("daemon", "refused"), ("profile", "is missing")]:
            with self.subTest(problem=problem):
                if problem == "daemon":
                    self.stub("nix", "echo refused >&2; exit 1")
                else:
                    self.stub("nix", "exit 0")
                    profile.unlink()
                result = self.run_task("install-nix", check=False)
                self.assertEqual(result.returncode, 1)
                self.assertIn(message, result.stderr)
                self.assertIn("nix-installer uninstall", result.stderr)
        self.assertFalse((self.home / "conf").exists())


class UninstallTest(TaskTestCase):
    """Remove Nix from a Linux host."""

    def test_accounts_keep_a_login_shell(self):
        self.stub("uname", "echo Linux")
        # Read standard input like sudo can, to catch a loop that shares it.
        self.stub("sudo", '[[ $1 != usermod ]] || cat > /dev/null; exec "$@"')
        self.stub("usermod", 'echo "$*" >> "$HOME/events"')
        self.stub_command(
            "root/nix/nix-installer", 'echo "installer $*" >> "$HOME/events"'
        )
        managed = "/run/system-manager/sw/bin"
        accounts = self.home / "accounts"
        accounts.write_text(
            f"root:x:0:0::/root:{managed}/bash\n"
            "native:x:1:1::/:/bin/bash\n"
            f"nobody:x:2:2::/:{managed}/nologin\n"
            f"unknown:x:3:3::/:{managed}/missing-shell\n"
            f"alias:x:4:4::/:{self.home}/alias/bash\n"
        )
        shell = self.system_file("nix/store/x/bin/bash")
        (self.home / "alias").symlink_to(shell.parent)
        timezone = self.system_file("etc/timezone", "native\n")
        hostname = self.root / "etc/hostname"
        hostname.symlink_to(self.system_file("nix/store/x-etc-hostname", "sample\n"))
        self.stub("getent", 'cat "$HOME/accounts"')
        self.run_task("nix:uninstall")
        events = (self.home / "events").read_text().splitlines()
        self.assertRegex(events[0], "^-s (/usr)?/bin/bash root$")
        self.assertIn("-s /bin/sh unknown", events)
        self.assertRegex(events[-2], "^-s (/usr)?/bin/bash alias$")
        self.assertEqual(events[-1], "installer uninstall")
        self.assertFalse(any(event.endswith(" native") for event in events))
        self.assertRegex(events[1], "^-s (/usr)?/s?bin/nologin nobody$")
        self.assertFalse(hostname.is_symlink())
        self.assertEqual(hostname.read_text(), "sample\n")
        self.assertEqual(timezone.read_text(), "native\n")

    def test_missing_installer_changes_nothing(self):
        self.stub("uname", "echo Linux")
        self.stub("sudo", 'touch "$HOME/changed"')
        self.stub("getent", "echo root:x:0:0::/root:/run/system-manager/sw/bin/bash")
        result = self.run_task("nix:uninstall", check=False)
        self.assertEqual(result.returncode, 1)
        self.assertIn("nix-installer not found", result.stderr)
        self.assertFalse((self.home / "changed").exists())

    def test_nix_stays_if_a_shell_cannot_be_restored(self):
        self.stub("uname", "echo Linux")
        self.stub("sudo", 'exec "$@"')
        self.stub("usermod", "exit 8")
        self.stub_command("root/nix/nix-installer", 'touch "$HOME/uninstalled"')
        shell = "/run/system-manager/sw/bin/bash"
        for getent in (f"echo root:x:0:0::/root:{shell}", "exit 3"):
            with self.subTest(getent=getent):
                self.stub("getent", getent)
                result = self.run_task("nix:uninstall", check=False)
                self.assertNotEqual(result.returncode, 0)
                self.assertFalse((self.home / "uninstalled").exists())


class LinuxSwitchTest(TaskTestCase):
    """Apply the configuration on the current Linux machine."""

    def _switch(self, *flags: str, check: bool = True, **env: str):
        """Run the Linux switch script for a sample host.

        Args:
            *flags: Nix flags.
            check: Whether a non-zero exit status is an error.
            **env: Environment variables.

        Returns:
            The finished process.
        """
        script = self.home / "scripts/switch-linux.sh"
        return self.invoke("bash", script, "sample", *flags, check=check, **env)

    def test_account_checks_precede_switch(self):
        self.stub(
            "nix",
            """if [[ $1 == eval ]]; then
  printf 'tester\\n/home/tester'
else
  touch "$HOME/built"
  exit 42
fi""",
        )
        self.stub(
            "getent",
            """[[ -n "$ACCOUNT" ]] || exit 2
printf 'tester:x:1000:1000::%s:/bin/bash\\n' "$ACCOUNT\"""",
        )
        self.stub("id", "echo tester")
        self.stub("sudo", "exit 50")
        for user, account in (
            ("wrong", "/home/tester"),
            ("tester", ""),
            ("tester", "/other"),
            ("tester", "/home/tester"),
        ):
            with self.subTest(user=user, account=account):
                result = self._switch(
                    check=False, HOME_MANAGER_USER=user, ACCOUNT=account
                )
                valid = user == "tester" and account == "/home/tester"
                self.assertEqual(result.returncode, 42 if valid else 1, result.stderr)
                self.assertEqual((self.home / "built").exists(), valid)

    def test_activation_uses_managed_home(self):
        self.stub(
            "nix",
            """if [[ $1 == eval ]]; then
  printf 'tester\\n/home/tester'
elif [[ $1 == config ]]; then
  echo "local ${!#}"
else
  echo "$*" >> "$HOME/builds"
fi""",
        )
        self.stub("getent", "echo tester:x:1000:1000::/home/tester:/bin/bash")
        self.stub(
            "id",
            """case $1 in
  -u) [[ $CALLER == root ]] && echo 0 || echo 1000 ;;
  *) echo "$CALLER" ;;
esac""",
        )
        self.stub("sudo", SUDO)
        self.stub("runuser", RUNUSER)
        self.stub("install", "exit 0")
        self.stub_command("result/bin/system-manager", 'printf "<%s>" "$@"; echo')
        self.stub_command(
            ".hm-result/activate",
            'echo "${SWITCHED:-direct}: $USER $HOME $HOME_MANAGER_BACKUP_EXT"',
        )
        for caller, switch in (
            ("tester", "direct"),
            ("admin", "sudo tester"),
            ("root", "runuser tester"),
        ):
            with self.subTest(caller=caller):
                result = self._switch(
                    "--show-trace",
                    "--verbose",
                    CALLER=caller,
                    HOME_MANAGER_USER="tester",
                )
                self.assertIn(
                    f'<switch><--flake><{self.home}#"sample"><--sudo>'
                    f"<--nix-option><show-trace><true><--verbose>{CACHE_OPTIONS}",
                    result.stdout.splitlines(),
                )
                self.assertIn(
                    f"{switch}: tester /home/tester hm_bak", result.stdout.splitlines()
                )
                builds = (self.home / "builds").read_text().splitlines()
                self.assertTrue(builds[-2].endswith("#system-manager"))
                self.assertTrue(
                    builds[-1].endswith(
                        '#homeConfigurations."sample".activationPackage'
                    )
                )
                self.assertTrue(all("--verbose" in call for call in builds))


class DarwinSwitchTest(TaskTestCase):
    """Apply the configuration on the current Mac."""

    def setUp(self):
        super().setUp()
        self.stub("uname", "echo Darwin")
        self.stub("hostname", "echo sample")
        self.stub("mise", "exit 1")
        self.stub("id", "echo 501")
        self.stub("sleep", "exit 0")
        self.stub("sudo", 'exec "$@"')
        self.stub("launchctl", 'echo "restart" >> "$HOME/calls"')
        # The build reports which settings the daemon would read.
        self.stub(
            "nix",
            f"""[[ $* != *" store ping "* ]] || exit 0
cd {self.root}/etc/nix
echo "build" $(cat nix.conf) $(cat nix.custom.conf 2> /dev/null) >> "$HOME/calls"
echo "$*" > "$HOME/build"
exit "${{BUILD:-0}}\"""",
        )
        self.stub_command(
            "result/sw/bin/darwin-rebuild", 'echo "rebuild $*" >> "$HOME/calls"'
        )

    def _calls(self) -> list[str]:
        """Take the commands logged since the last call.

        Returns:
            One entry per command.
        """
        log = self.home / "calls"
        calls = log.read_text().splitlines()
        log.unlink()
        return calls

    def _configs(self) -> dict[str, str]:
        """Read the Nix configuration directory.

        Returns:
            File contents by name.
        """
        directory = self.root / "etc/nix"
        return {path.name: path.read_text() for path in directory.iterdir()}

    def test_flags(self):
        self.system_file("etc/nix/nix.conf", "nix-darwin")
        for debug, flags in [("false", ""), ("true", " --show-trace --verbose")]:
            with self.subTest(debug=debug):
                self.run_task("nix:switch", usage_debug=debug)
                self.assertEqual(
                    self._calls(),
                    [
                        "build nix-darwin",
                        f"rebuild switch --flake {self.home}#sample{flags}",
                    ],
                )
                build = (self.home / "build").read_text().strip()
                self.assertIn(f"nix-command flakes{flags} --out-link", build)
                self.assertTrue(
                    build.endswith("#darwinConfigurations.sample.system"), build
                )

    def test_first_run_moves_unmanaged_settings_aside(self):
        self.system_file("nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh")
        self.system_file("etc/nix/nix.conf", "installer")
        self.system_file("etc/nix/nix.custom.conf", "custom")
        # A failed build must leave the settings alone.
        env = {"usage_hostname": "sample", "CI": "false"}
        self.run_task("activate", check=False, BUILD="1", **env)
        self.assertEqual(self._calls(), ["build installer custom"])
        self.assertEqual(
            self._configs(), {"nix.conf": "installer", "nix.custom.conf": "custom"}
        )

        moved = {
            "nix.conf.before-nix-darwin": "installer",
            "nix.custom.conf.before-nix-darwin": "custom",
        }
        self.run_task("activate", **env)
        self.assertEqual(self._calls()[0], "build installer custom")
        self.assertEqual(self._configs(), moved)

        # The next run is a retry: nix-darwin didn't write its nix.conf.
        self.run_task("activate", **env)
        self.assertEqual(self._calls()[:2], ["restart", "build installer custom"])
        self.assertEqual(self._configs(), moved)

    def test_later_runs_keep_custom_settings(self):
        self.system_file("run/current-system/darwin-version")
        configs = {"nix.conf": "nix-darwin", "nix.custom.conf": "custom"}
        for name, text in configs.items():
            self.system_file(f"etc/nix/{name}", text)
        self.run_task("nix:switch")
        self.assertEqual(self._configs(), configs)

    def test_later_runs_keep_installer_settings_aside(self):
        configs = {
            "nix.conf": "nix-darwin",
            "nix.conf.before-nix-darwin": "installer",
            "nix.custom.conf.before-nix-darwin": "custom",
        }
        for name, text in configs.items():
            self.system_file(f"etc/nix/{name}", text)
        self.run_task("nix:switch")
        self.assertEqual(self._configs(), configs)

    def test_ci_only_evaluates(self):
        self.system_file("nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh")
        # Nix reports the type even if the options used by the build throw.
        self.stub(
            "nix",
            """echo "$1" >> "$HOME/calls"
if [[ $* != *.drvPath ]]; then echo derivation; exit; fi
if [[ -n ${BROKEN:-} ]]; then echo "error: bad option" >&2; exit 1; fi
echo /store/system.drv""",
        )
        result = self.run_task("activate", usage_hostname="sample")
        self.assertEqual(self._calls(), ["eval"])
        self.assertNotIn("system.drv", result.stdout)
        result = self.run_task("activate", check=False, BROKEN="1")
        self.assertEqual(result.returncode, 1)
        self.assertIn("bad option", result.stderr)


class DeployTest(TaskTestCase):
    """Deploy to a remote Linux host."""

    def setUp(self):
        super().setUp()
        self.bin = self.root / "nix/var/nix/profiles/default/bin"
        (self.home / "systems/x86_64-linux/sample").mkdir(parents=True)
        self.stub(
            "nix",
            """case "$*" in
  *config.home*) printf 'tester\\n/srv/test $HOME' ;;
  *githubUsername*) echo tester ;;
  path-info*) echo "$HOME/generation" ;;
  "config show "*) echo "local ${!#}" ;;
esac""",
        )
        self.stub("curl", "echo public-key")
        self.stub_command(
            "result/bin/system-manager", 'printf "<%s>" "$@" > "$HOME/system"'
        )
        self.stub(
            "ssh",
            """case "$1 $2" in
  "-o "*) exit 0 ;;
  "-G "*) echo "user ${SSH_USER:-admin}" ;;
  "-n "*) [[ $* == "-n example sudo -n true" ]]; exit "${SUDO:-1}" ;;
  "-t "*) printf '%s' "$3" > "$HOME/setup"; exit "${SETUP:-0}" ;;
  *" bash -s "*) printf '%s' "$2" > "$HOME/activation"; cat > "$HOME/stdin" ;;
  *) exit 1 ;;
esac""",
        )

    def _deploy(self, check: bool = True, **env: str):
        """Deploy the sample host.

        Args:
            check: Whether a non-zero exit status is an error.
            **env: Environment variables.

        Returns:
            The finished process.
        """
        return self.run_task(
            "nix:deploy", check, usage_name="sample", usage_host="example", **env
        )

    def _start_target(self) -> None:
        """Turn the fixture into a target that has no Nix yet.

        It logs in as an account that needs sudo. Installing Nix moves a
        prepared profile into place and logs the installation.
        """
        result = self._deploy(check=False, SETUP="42")
        self.assertEqual(result.returncode, 42, result.stdout + result.stderr)
        (self.home / "nix").unlink()
        # Hide any Nix this machine has, so the target really lacks it.
        self.env["PATH"] = f"{self.home}:{self.root}/usr/local/bin:/usr/bin:/bin"

        self.stub("id", "if [[ $1 == -un ]]; then echo admin; else echo 1000; fi")
        # Commands work after sudo -v, or without it if NOPASSWD is set. Like
        # sudo, -v always asks for the password that another rule needs.
        self.stub(
            "sudo",
            """case $1 in
  -v) echo >> "$HOME/passwords"; exit ;;
  -n) [[ -n ${NOPASSWD:-} ]] || exit 1; shift ;;
esac
exec "$@\"""",
        )
        self.stub("uname", "echo Linux")
        self.stub("systemctl", 'echo "$*" >> "$HOME/restarts"')
        self.skip_waits()
        self.stub_command(
            "profile/bin/nix", '[[ $1 == --version ]] || exit "${PING:-0}"'
        )
        self.stub_command("profile/bin/nix-store", "exit 0")
        profile_script = self.home / "profile/etc/profile.d/nix-daemon.sh"
        profile_script.parent.mkdir(parents=True)
        profile_script.write_text(f'PATH="{self.bin}:$PATH"\n')
        installer = self.home / "installer"
        installer.write_text(f"""echo "$*" >> "$HOME/installs"
mkdir -p "{self.bin.parent.parent}"
mv "$HOME/profile" "{self.bin.parent}"
""")
        self.stub("curl", 'cat "$HOME/installer"')

    def _login(
        self, command: str, stdin: Path | str = "/dev/null", check: bool = True, **env
    ) -> subprocess.CompletedProcess[str]:
        """Run a captured SSH command like sshd, in the account's login shell.

        Args:
            command: Fixture file that holds the command.
            stdin: File to use as standard input.
            check: Whether a non-zero exit status is an error.
            **env: Environment variables.

        Returns:
            The finished process.
        """
        text = (self.home / command).read_text()
        return self.invoke(
            "/bin/sh",
            "-c",
            '/bin/sh -c "$1" < "$2"',
            "_",
            text,
            stdin,
            check=check,
            **env,
        )

    def test_setup_expands_only_on_target(self):
        for name in ("id", "sudo", "systemctl"):
            self.stub(name, 'touch "$HOME/expanded-locally"; echo 0')
        self._start_target()
        self.assertFalse((self.home / "expanded-locally").exists())
        for _ in range(2):
            self._login("setup")
        links = self.root / "usr/local/bin"
        for name in ("nix", "nix-store"):
            self.assertEqual((links / name).readlink(), self.bin / name)
        self.assertEqual((self.home / "installs").read_text(), "install\n")
        cache = self.run_library("cache_nix_conf").stdout
        self.assertEqual(
            (self.root / "etc/nix/nix.conf").read_text(),
            f"extra-trusted-users = admin\n{cache}",
        )
        restarts = (self.home / "restarts").read_text().splitlines()
        self.assertEqual(restarts, ["restart nix-daemon.service"] * 2)

    def test_interrupted_setup_does_not_reinstall(self):
        self._start_target()
        self.system_file("usr/local", "in the way of the links")
        self.assertNotEqual(self._login("setup", check=False).returncode, 0)
        (self.root / "usr/local").unlink()
        self._login("setup")
        self.assertEqual((self.home / "installs").read_text(), "install\n")
        self.assertTrue((self.root / "usr/local/bin/nix").exists())

    def test_setup_reports_an_interrupted_installation(self):
        self._start_target()
        self.system_file("nix/receipt.json")
        result = self._login("setup", check=False)
        self.assertEqual(result.returncode, 1)
        self.assertIn("nix-installer uninstall", result.stderr)
        self.assertNotIn("SSH PATH", result.stderr)
        self.assertFalse((self.home / "installs").exists())

    def test_setup_asks_for_a_password_only_if_needed(self):
        self._start_target()
        self._login("setup", NOPASSWD="1")
        self.assertFalse((self.home / "passwords").exists())
        self._login("setup")
        self.assertEqual((self.home / "passwords").read_text(), "\n")

    def test_system_manager_asks_for_a_password_only_if_needed(self):
        for user, status, flags in [
            ("admin", "0", "<--sudo>"),
            ("admin", "1", "<--ask-sudo-password>"),
            ("root", "1", ""),
        ]:
            with self.subTest(user=user, status=status):
                self._deploy(SSH_USER=user, SUDO=status)
                self.assertEqual(
                    (self.home / "system").read_text(),
                    "<--target-host><example><switch>"
                    f'<--flake><.#systemConfigs."sample">{flags}{CACHE_OPTIONS}',
                )

    def test_setup_fails_without_a_working_daemon(self):
        self._start_target()
        result = self._login("setup", check=False, PING="1")
        self.assertEqual(result.returncode, 1)
        self.assertIn("did not answer", result.stderr)
        self.stub("systemctl", "echo no such unit >&2; exit 5")
        result = self._login("setup", check=False)
        self.assertEqual(result.returncode, 1)
        self.assertIn("no such unit", result.stderr)
        self.assertIn("nix-installer uninstall", result.stderr)

    def test_missing_nix_store_stops_before_linking(self):
        self._start_target()
        self.stub("nix", "exit 0")
        self.stub("curl", "exit 99")
        result = self._login("setup", check=False)
        self.assertEqual(result.returncode, 1)
        self.assertIn("Expected nix and nix-store", result.stderr)
        self.assertFalse((self.root / "usr").exists())

    def test_home_is_activated_on_target(self):
        self._deploy(usage_debug="true")
        self.assertEqual(
            (self.home / "system").read_text(),
            "<--target-host><example><switch><--nix-option><show-trace><true><--verbose>"
            f'<--flake><.#systemConfigs."sample"><--ask-sudo-password>{CACHE_OPTIONS}',
        )

        self.stub("getent", "echo 'tester:x:1000:1000::/srv/test $HOME:/bin/bash'")
        self.stub(
            "id", "if [[ $1 == -un ]]; then echo $CALLER; else echo $CALLER_ID; fi"
        )
        self.stub("sudo", SUDO)
        self.stub("runuser", RUNUSER)
        self.stub("install", 'echo "install $*"')
        self.stub_command(
            "generation/activate",
            'echo "${SWITCHED:-direct}: $USER $HOME $HOME_MANAGER_BACKUP_EXT"',
        )
        for caller, caller_id, switch in (
            ("tester", "1000", "direct"),
            ("admin", "1001", "sudo tester"),
            ("root", "0", "runuser tester"),
        ):
            with self.subTest(caller=caller):
                result = self._login(
                    "activation",
                    self.home / "stdin",
                    CALLER=caller,
                    CALLER_ID=caller_id,
                )
                self.assertIn(
                    f"{switch}: tester /srv/test $HOME hm_bak",
                    result.stdout.splitlines(),
                )
