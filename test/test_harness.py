"""Tests for the harnesses that drive disposable Tart and container guests."""

from support import BOOTSTRAP, ROOT, FixtureTestCase

HARNESS = ROOT / "test"

# The VM outlives any scenario here, but still exits if a test leaks it.
RUNNING_VM = 'echo $$ > "$HOME/pid"; exec sleep 25'


class HarnessTestCase(FixtureTestCase):
    """Run harnesses with /bin/bash, which is Bash 3.2 on macOS."""

    def unset_variable_in(self, command: str) -> str:
        """Make a command use an unset variable in the shell that calls it.

        Args:
            command: Command to replace with a shell function.

        Returns:
            File to pass as BASH_ENV.
        """
        path = self.home / "unset-variable"
        path.write_text(command + """() { echo "$NOPE"; }\n""")
        return str(path)


class LibTest(FixtureTestCase):
    """Poll guests until they are ready."""

    def _wait_until(self, seconds: int, *command: str):
        """Run wait_until from the shared library.

        Args:
            seconds: Time limit to pass.
            *command: Command to retry.

        Returns:
            The finished process.
        """
        return self.invoke(
            "bash",
            "-euc",
            'source "$1"; shift; wait_until "$@"',
            "_",
            HARNESS / "lib.sh",
            str(seconds),
            *command,
            check=False,
        )

    def test_wait_until_retries_quietly(self):
        self.stub(
            "ready",
            'echo noise; echo x >> "$HOME/tries"; [[ $(wc -l < "$HOME/tries") -eq $1 ]]',
        )
        result = self._wait_until(30, "ready", "2")
        self.assertEqual((result.returncode, result.stdout), (0, ""))
        self.assertEqual((self.home / "tries").read_text(), "x\nx\n")

    def test_wait_until_times_out(self):
        self.stub("ready", 'echo x >> "$HOME/tries"; exit 7')
        self.assertEqual(self._wait_until(0, "ready").returncode, 1)
        self.assertEqual((self.home / "tries").read_text(), "x\n")

    def test_guest_name_needs_a_uuid(self):
        self.stub("uuidgen", 'echo ABC; exit "$STATUS"')
        for status, name in ((0, "nix-test-abc\n"), (1, "")):
            with self.subTest(status=status):
                result = self.invoke(
                    "bash",
                    "-c",
                    'source "$1"; new_guest_name',
                    "_",
                    HARNESS / "lib.sh",
                    STATUS=str(status),
                    check=False,
                )
                self.assertEqual((result.returncode, result.stdout), (status, name))


class TartTest(HarnessTestCase):
    """Bootstrap a disposable macOS guest."""

    def _stub_host(self, run: str) -> None:
        """Set up a pushed checkout and an Apple Silicon host with Tart.

        Args:
            run: Script body for the VM process. The guest is reachable while the
                pid file exists.
        """
        self.invoke("git", "init", "-q", "-b", "feature/mac")
        self.invoke(
            "git", "remote", "add", "origin", "https://github.com/example/config"
        )
        self.commit()
        self.invoke("git", "update-ref", "refs/remotes/origin/feature/mac", "HEAD")
        (self.home / "test").symlink_to(HARNESS)
        (self.home / "scripts").symlink_to(ROOT / "scripts")
        (self.home / "bootstrap.sh").symlink_to(BOOTSTRAP)
        self.stub("uname", "if [[ $1 == -s ]]; then echo Darwin; else echo arm64; fi")
        self.stub("uuidgen", "echo TEST")
        self.stub("vm", run)
        self.stub("ssh-keygen", 'touch "${!#}" "${!#}.pub"')
        self.stub(
            "tart",
            """echo "$1" >> "$HOME/events"
case $1 in
  run) exec vm ;;
  exec) test -e "$HOME/pid" ;;
  ip) echo 192.0.2.1 ;;
  stop) kill "$(cat "$HOME/pid")"; rm "$HOME/pid" ;;
  delete) test "$2" = nix-test-test ;;
esac""",
        )
        self.stub(
            "ssh",
            """test -e "$HOME/pid" || exit 1
if [[ ${!#} == -s ]]; then
  cat > "$HOME/guest"
  exit "$RESULT"
fi""",
        )

    def test_gui_login_is_rejected(self):
        self.stub("uname", "echo Darwin")
        self.stub("id", "if [[ $1 == -un ]]; then echo admin; else echo 501; fi")
        self.stub("launchctl", "[[ $1 == print && $2 == gui/501 ]]")
        self.stub("sudo", "exit 42")
        result = self.invoke(
            "bash",
            HARNESS / "macos-guest.sh",
            REPO="example/config",
            BRANCH="feature/mac",
            host="sample",
            check=False,
        )
        self.assertEqual(result.returncode, 1)
        self.assertIn("GUI session", result.stderr)

    def test_bootstrap_lifecycle(self):
        self._stub_host(RUNNING_VM)
        for status in (0, 42):
            with self.subTest(status=status):
                events = self.home / "events"
                events.write_text("")
                result = self.invoke(
                    "/bin/bash",
                    "test/bootstrap-macos.sh",
                    "sample",
                    RESULT=str(status),
                    check=False,
                )
                self.assertEqual(result.returncode, status, result.stderr)
                calls = events.read_text().splitlines()
                self.assertEqual(calls.count("run"), 2)
                self.assertEqual(calls.count("stop"), 2)
                self.assertEqual(calls[-1], "delete")

    def test_unset_variable_fails(self):
        self._stub_host(RUNNING_VM)
        result = self.invoke(
            "/bin/bash",
            "test/bootstrap-macos.sh",
            "sample",
            BASH_ENV=self.unset_variable_in("ssh-keygen"),
            check=False,
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("NOPE: unbound variable", result.stderr)
        self.assertEqual((self.home / "events").read_text().splitlines()[-1], "delete")

    def test_guest_receives_source_and_host(self):
        self._stub_host(RUNNING_VM)
        self.invoke("bash", "test/bootstrap-macos.sh", "sample", RESULT="0")
        # Outside a Mac the guest script stops at its first check, after its
        # required settings were found. Report what it was given on the way out.
        self.stub("uname", "echo Linux")
        report = self.home / "report"
        report.write_text("""trap 'echo "$REPO $BRANCH $host"' EXIT\n""")
        result = self.invoke("bash", "guest", BASH_ENV=str(report), check=False)
        self.assertIn("Expected the admin account", result.stderr)
        self.assertEqual(result.stdout, "example/config feature/mac sample\n")

    def test_exited_vm_ends_the_wait(self):
        self._stub_host("exit 1")
        result = self.invoke("bash", "test/bootstrap-macos.sh", "sample", check=False)
        self.assertEqual(result.returncode, 1)
        self.assertIn("failed to become ready", result.stderr)
        calls = (self.home / "events").read_text().splitlines()
        self.assertEqual(calls.count("run"), 1)
        self.assertEqual(calls[-1], "delete")


class ContainerTest(HarnessTestCase):
    """Run a scenario against a disposable Linux guest."""

    def _stub_guest(self) -> None:
        """Set up a guest that runs until it is stopped or deleted."""
        self.stub("uuidgen", "echo EXAMPLE-ID")
        self.stub(
            "container",
            """echo "$*" >> "$HOME/calls"
case "$1" in
  run) touch "$HOME/ready"
       for _ in {1..400}; do
         [[ ! -e "$HOME/stopped" ]] || exit 0
         sleep 0.05
       done
       touch "$HOME/expired"
       exit 1 ;;
  exec) test -f "$HOME/ready" ;;
  stop|delete) [[ "$CLEANUP" == ok ]] && touch "$HOME/stopped" ;;
esac""",
        )

    def test_cleanup_and_status(self):
        self._stub_guest()
        for status, cleanup in ((0, "ok"), (7, "ok"), (7, "fail"), (0, "fail")):
            with self.subTest(status=status, cleanup=cleanup):
                for name in ("ready", "stopped", "calls"):
                    (self.home / name).unlink(missing_ok=True)
                result = self.invoke(
                    "/bin/bash",
                    "-ec",
                    'source "$1"; scenario() { return "$RESULT"; }; with_test_container scenario',
                    "_",
                    HARNESS / "with-container.sh",
                    RESULT=str(status),
                    CLEANUP=cleanup,
                    check=False,
                )
                # A guest left behind fails a run that passed.
                expected = 1 if (status, cleanup) == (0, "fail") else status
                self.assertEqual(result.returncode, expected, result.stderr)
                calls = (self.home / "calls").read_text()
                self.assertIn("run --rm --name nix-test-example-id", calls)
                self.assertIn("stop nix-test-example-id", calls)
                self.assertFalse((self.home / "expired").exists())
                if cleanup == "fail":
                    self.assertIn("delete --force nix-test-example-id", calls)
                    self.assertIn("nix-test-example-id", result.stderr)

    def test_scenario_must_finish(self):
        self._stub_guest()
        run = "with_test_container scenario"
        for scenario, call, statuses, message in (
            # Newer Bash versions exit 127 for an unset variable.
            ('echo "$NOPE"', run, (1, 127), "NOPE: unbound variable"),
            # A caller that handles the failure disables errexit.
            ("return 7", f"{run} || exit", (7,), ""),
        ):
            with self.subTest(scenario=scenario):
                for name in ("ready", "stopped", "calls"):
                    (self.home / name).unlink(missing_ok=True)
                result = self.invoke(
                    "/bin/bash",
                    "-ec",
                    f'source "$1"; scenario() {{ {scenario}; }}; {call}',
                    "_",
                    HARNESS / "with-container.sh",
                    CLEANUP="ok",
                    check=False,
                )
                self.assertIn(result.returncode, statuses)
                self.assertIn(message, result.stderr)
                calls = (self.home / "calls").read_text()
                self.assertIn("stop nix-test-example-id", calls)

    def test_deploy_status(self):
        self._stub_guest()
        (self.home / "test").symlink_to(HARNESS)
        (self.home / ".ssh").mkdir()
        for key in ("id_ed25519", "id_ed25519.pub"):
            (self.home / ".ssh" / key).touch()
        stages = self.home / "stages"
        stages.mkdir()
        self.stub(
            "rsync",
            'mkdir -p "${!#}/templates/linux"; touch "${!#}"/templates/linux/{system,home}.nix',
        )
        self.stub("jq", "echo 192.0.2.1")
        for command in ("ssh", "ssh-keygen", "ssh-keyscan"):
            self.stub(command, "")
        self.stub("mise", '[[ $1 != run ]] || exit "$RESULT"')
        for status, env in (
            (0, {}),
            (7, {}),
            (1, {"BASH_ENV": self.unset_variable_in("rsync")}),
        ):
            with self.subTest(status=status):
                for name in ("ready", "stopped", "calls"):
                    (self.home / name).unlink(missing_ok=True)
                result = self.invoke(
                    "/bin/bash",
                    ROOT / "mise-tasks/test/deploy",
                    TMPDIR=str(stages),
                    RESULT=str(status),
                    CLEANUP="ok",
                    check=False,
                    **env,
                )
                # Newer Bash versions exit 127 for an unset variable.
                if env:
                    self.assertNotEqual(result.returncode, 0)
                    self.assertIn("NOPE: unbound variable", result.stderr)
                else:
                    self.assertEqual(result.returncode, status, result.stderr)
                self.assertEqual(list(stages.iterdir()), [])
