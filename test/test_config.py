"""Regression tests using disposable homes and local checkouts."""

import fcntl
import json
import os
import shlex
import shutil
import subprocess
import sys
import tempfile
import tomllib
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TASKS = tomllib.loads((ROOT / "mise.toml").read_text())["tasks"]
INCLUDE = "Include ~/.ssh/config.d/nix.conf"


class ConfigTest(unittest.TestCase):
    """Exercise real task bodies with a temporary home and stubbed system commands."""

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

    def invoke(self, *args, check=True, **env):
        """Run a command in the fixture and capture its output."""
        return subprocess.run(
            args,
            cwd=self.home,
            env=self.env | env,
            check=check,
            text=True,
            capture_output=True,
            timeout=15,
        )

    def stub(self, name, body):
        """Put a Bash script ahead of the real command in the fixture's PATH."""
        command = self.home / name
        command.write_text("#!/bin/bash\nset -eu\n" + body + "\n")
        command.chmod(0o755)

    def test_toml_defaults(self):
        target = self.home / "config.toml"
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
                target.write_text(content)
                target.chmod(0o640)
                expected = tomllib.loads(content)
                expected.setdefault(prompt, True)
                expected.setdefault("plugin", {}).setdefault("compose", {}).setdefault(
                    idle, 30
                )
                args = (
                    sys.executable,
                    ROOT / "home/activation/seed_toml.py",
                    target,
                    json.dumps(defaults),
                )
                self.invoke(*args)
                first = target.read_text()
                self.assertEqual(tomllib.loads(first), expected)
                self.assertEqual(target.stat().st_mode & 0o777, 0o640)
                if "# keep" in content:
                    self.assertIn("# keep", first)
                self.invoke(*args)
                self.assertEqual(target.read_text(), first)

    def test_worktrunk_seed_waits_for_save(self):
        target = self.home / "config.toml"
        target.write_text("# existing settings\n")
        with target.with_suffix(".toml.lock").open("a+") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            with subprocess.Popen(
                [
                    sys.executable,
                    ROOT / "home/activation/seed_toml.py",
                    target,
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
                    saved.replace(target)
                finally:
                    fcntl.flock(lock, fcntl.LOCK_UN)
                self.assertEqual(process.wait(timeout=5), 0)
        settings = tomllib.loads(target.read_text())
        self.assertEqual(settings["projects"]["example"]["worktree-path"], "../example")
        self.assertTrue(settings["skip-shell-integration-prompt"])

    def test_invalid_toml_and_external_links_survive(self):
        target = self.home / "config.toml"
        target.write_text("bad = [")
        update = ROOT / "home/activation/seed_toml.py"
        result = self.invoke(sys.executable, update, target, '{"key":1}', check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(target.read_text(), "bad = [")
        link = self.home / "external.toml"
        link.symlink_to(target)
        self.invoke(sys.executable, update, link, '{"key":1}')
        self.assertTrue(link.is_symlink())
        self.assertEqual(target.read_text(), "bad = [")

    def test_managed_worktrunk_config_needs_no_lock(self):
        target = self.home / "config.toml"
        target.symlink_to(self.home / "external.toml")
        self.invoke(
            sys.executable,
            ROOT / "home/activation/seed_toml.py",
            target,
            "{}",
            "--lock",
        )
        self.assertTrue(target.is_symlink())
        self.assertFalse(target.with_suffix(".toml.lock").exists())

    def test_ssh_include_is_global_and_unique(self):
        target = self.home / ".ssh/config"
        script = ROOT / "home/activation/ssh-include.sh"
        self.invoke("bash", script)
        self.assertEqual(target.read_text(), INCLUDE + "\n")
        self.assertEqual(target.stat().st_mode & 0o777, 0o600)
        target.write_text(
            f"Host example\n  {INCLUDE}\nMatch all\n{INCLUDE}\n"
            '  include "~/.ssh/config.d/nix.conf" # managed\n'
        )
        for _ in range(2):
            self.invoke("bash", script)
            self.assertEqual(
                target.read_text(), f"{INCLUDE}\nHost example\nMatch all\n"
            )

    def test_ssh_leaves_external_files_alone(self):
        target = self.home / ".ssh/config"
        target.parent.mkdir()
        other = self.home / "other"
        target.symlink_to(other)
        script = ROOT / "home/activation/ssh-include.sh"
        self.invoke("bash", script)
        self.assertFalse(other.exists())
        other.write_text("Host example\n")
        self.invoke("bash", script)
        self.assertTrue(target.is_symlink())
        self.assertEqual(other.read_text(), "Host example\n")

    def test_origin_selection(self):
        self.invoke("git", "init", "-q")
        self.stub("xcode-select", "exit 0")
        self.stub("mise", "if [[ $1 == plugin ]]; then echo nix; else pwd; fi")
        script = ROOT / "bootstrap.sh"
        for origin in (
            "https://github.com/Fork/Config.git/",
            "ssh://git@github.com/Fork/Config.git",
            "git@github.com:Fork/Config",
            "git@github.com:Fork/Config.git",
        ):
            self.invoke("git", "config", "remote.origin.url", origin)
            result = self.invoke("bash", script, "--print-origin")
            self.assertEqual(result.stdout, "fork/config")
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
        self.invoke("git", "checkout", "--detach", "-q")
        self.env["GITHUB_WORKSPACE"] = str(self.home)
        result = self.invoke("bash", script, "example", REPO="Fork/Config")
        self.assertEqual(result.stdout.splitlines()[-1], str(self.home))
        result = self.invoke(
            "bash", script, "example", REPO="Wrong/Config", check=False
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("CI checkout", result.stderr)
        result = self.invoke(
            "bash",
            script,
            "example",
            REPO="Fork/Config",
            check=False,
            GITHUB_WORKSPACE=str(self.home.parent),
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("CI checkout", result.stderr)
        result = self.invoke(
            "bash",
            script,
            "example",
            REPO="Fork/Config",
            BRANCH="main",
            check=False,
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("requested branch", result.stdout)

    def test_bootstrap_checks_platform_before_setup(self):
        self.stub("uname", 'case "$1" in -s) echo "$OS" ;; -m) echo "$ARCH" ;; esac')
        self.stub("xcode-select", 'touch "$HOME/prerequisites"')
        self.stub("git", "if [[ $1 == clone ]]; then exit 73; fi; exit 1")
        script = ROOT / "bootstrap.sh"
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
                    script,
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

    def test_host_platforms(self):
        self.invoke("git", "init", "-q")
        shutil.copy(ROOT / "bootstrap.sh", self.home)
        shutil.copytree(ROOT / "templates", self.home / "templates")
        for os_name, arch, allowed in [
            ("darwin", "aarch64", True),
            ("darwin", "x86_64", False),
            ("linux", "aarch64", True),
            ("linux", "x86_64", True),
            ("linux", "riscv64", False),
        ]:
            with self.subTest(os=os_name, arch=arch):
                result = self.invoke(
                    "bash",
                    "-c",
                    TASKS["add-host"]["run"],
                    check=False,
                    usage_hostname="sample",
                    usage_os=os_name,
                    usage_arch=arch,
                    usage_user="tester",
                    usage_github="tester",
                )
                folder = "hosts" if os_name == "darwin" else "systems"
                target = self.home / folder / f"{arch}-{os_name}" / "sample"
                self.assertEqual(result.returncode == 0, allowed, result.stderr)
                self.assertEqual(target.exists(), allowed)

    def test_account_checks_precede_switch(self):
        self.invoke("git", "init", "-q")
        self.stub("mise", TASKS["hm-user"]["run"])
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
            '''[[ -n "$ACCOUNT" ]] || exit 2
printf 'tester:x:1000:1000::%s:/bin/bash\\n' "$ACCOUNT"''',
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
                result = self.invoke(
                    "bash",
                    ROOT / "scripts/switch-linux.sh",
                    "sample",
                    check=False,
                    usage_hostname="sample",
                    HOME_MANAGER_USER=user,
                    ACCOUNT=account,
                )
                valid = user == "tester" and account == "/home/tester"
                self.assertEqual(result.returncode, 42 if valid else 1, result.stderr)
                self.assertEqual((self.home / "built").exists(), valid)

    def test_mac_switch_flags(self):
        self.invoke("git", "init", "-q")
        self.stub("uname", "echo Darwin")
        self.stub("hostname", "echo sample")
        self.stub("mise", "exit 1")
        self.stub("sudo", 'printf "%s\\n" "$@"')
        for debug, flags in [("false", []), ("true", ["--show-trace", "--verbose"])]:
            with self.subTest(debug=debug):
                result = self.invoke(
                    "bash",
                    "-c",
                    TASKS["nix:switch"]["run"],
                    usage_debug=debug,
                )
                self.assertEqual(
                    result.stdout.strip().splitlines(),
                    [
                        "darwin-rebuild",
                        "switch",
                        "--flake",
                        f"{self.home}#sample",
                        *flags,
                    ],
                )

    def remote_bootstrap(self):
        """Capture the deployment command sent to a host missing Nix tools."""
        self.invoke("git", "init", "-q")
        (self.home / "systems/x86_64-linux/sample").mkdir(parents=True)
        self.stub("nix", "echo tester")
        self.stub("curl", "echo public-key")
        self.stub(
            "ssh",
            """case "$1" in
          -o) exit 0 ;;
          -t) echo "$3" > "$HOME/remote"; exit 42 ;;
          *) exit 1 ;;
        esac""",
        )
        result = self.invoke(
            "bash",
            "-c",
            TASKS["nix:deploy"]["run"],
            usage_name="sample",
            usage_host="example",
            check=False,
        )
        self.assertEqual(result.returncode, 42, result.stdout + result.stderr)
        return (self.home / "remote").read_text()

    def test_remote_install_expands_only_on_target(self):
        remote = self.remote_bootstrap()
        self.assertIn("$(id -u)", remote)
        self.assertIn('"${SUDO[@]}" mkdir', remote)
        self.assertIn("$(seq 1 30)", remote)
        self.invoke("bash", "-n", "-c", shlex.split(remote)[2])

    def test_missing_nix_store_stops_before_linking(self):
        script = shlex.split(self.remote_bootstrap())[2]
        script = script.replace("/nix/var/nix/profiles/default/bin", "$HOME")
        # The isolated PATH contains nix but no nix-store or system commands.
        self.stub("id", "echo 1000")
        self.stub("sudo", "[[ $1 == -v ]]")
        self.stub("curl", "exit 99")
        result = self.invoke(
            "/bin/bash", "-c", script, PATH=str(self.home), check=False
        )
        self.assertEqual(result.returncode, 1)
        self.assertIn("Expected nix and nix-store", result.stderr)

    def test_linux_activation_uses_managed_home(self):
        self.invoke("git", "init", "-q")
        self.stub("mise", "printf 'tester\\n/home/tester\\n'")
        self.stub("nix", 'echo "$*" >> "$HOME/builds"')
        self.stub("id", 'echo "$CALLER"')
        self.stub("sudo", 'if [[ $1 == -u ]]; then shift 2; exec "$@"; fi')
        for name, body in [
            ("result/bin/system-manager", 'echo "$*"'),
            (".hm-result/activate", 'echo "$USER $HOME $HOME_MANAGER_BACKUP_EXT"'),
        ]:
            (self.home / name).parent.mkdir(parents=True)
            self.stub(name, body)
        for caller in ("tester", "admin"):
            with self.subTest(caller=caller):
                result = self.invoke(
                    "bash",
                    ROOT / "scripts/switch-linux.sh",
                    "sample",
                    "--show-trace",
                    "--verbose",
                    CALLER=caller,
                )
                self.assertIn(
                    f"switch --flake {self.home}#sample --sudo --nix-option show-trace true --verbose",
                    result.stdout.splitlines(),
                )
                self.assertIn("tester /home/tester hm_bak", result.stdout.splitlines())
                builds = (self.home / "builds").read_text().splitlines()
                self.assertTrue(builds[-2].endswith("#system-manager"))
                self.assertTrue(
                    builds[-1].endswith("#homeConfigurations.sample.activationPackage")
                )
                self.assertTrue(all("--verbose" in call for call in builds))

    def test_ls_option_values(self):
        self.stub("eza", 'printf "%s\\n" "$@"')
        wrapper = ROOT / "home/common/ls.zsh"
        args = ("zsh", "-fc", 'source "$1"; shift; ls "$@"', "_", wrapper)
        modified = "--sort=modified"
        reverse = "--reverse"
        for tokens, expected in [
            (["-a", "-I.git"], ["-a", "-I.git"]),
            (["-screated"], ["-screated"]),
            (["-Fnever"], ["-Fnever"]),
            (["-t"], [modified, reverse]),
            (["-r"], [reverse]),
            (["-lt"], [modified, reverse, "-l"]),
            (["-ltr"], [modified, "-l"]),
            (["-lt", "--reverse"], [modified, "-l"]),
            (["--", "--reverse"], ["--", "--reverse"]),
            (["-ltI.git"], [modified, reverse, "-lI.git"]),
            (["-lt", "-Ireport"], [modified, reverse, "-l", "-Ireport"]),
            (["--", "-ltr"], ["--", "-ltr"]),
        ]:
            with self.subTest(tokens=tokens):
                self.assertEqual(
                    self.invoke(*args, *tokens).stdout.splitlines(),
                    ["--icons=auto", "--git", *expected],
                )

    def test_container_argument_boundaries(self):
        self.stub("container", 'printf "%s\\n" "$@"')
        self.env["HOMEBREW_PREFIX"] = str(self.home)
        wrapper = ROOT / "home/darwin/container.zsh"
        args = ("zsh", "-fc", 'source "$1"; shift; container "$@"', "_", wrapper)
        self.assertEqual(self.invoke(*args, "run", "img").stdout, "run\nimg\n")
        binary = (
            self.home
            / "libexec/container-plugins/container-krun-runtime/bin/container-krun-runtime"
        )
        binary.parent.mkdir(parents=True)
        binary.touch(mode=0o755)
        default = self.invoke(
            *args, "run", "img", CONTAINER_DEFAULT_PLATFORM="linux/amd64"
        )
        self.assertEqual(default.stdout, "run\nimg\n")
        for tokens, position in [
            (["run", "--virtualization", "img"], None),
            (["create", "--network", "demo", "img"], None),
            (["run", "--network=demo,alias=db", "img"], None),
            (["run", "--network", "none", "img"], 1),
            (["create", "--network=none", "--virtualization", "img"], None),
            (["run", "--network=demo", "--runtime", "custom", "img"], None),
            (["run", "--label", "--network", "img", "--virtualization"], 1),
            (["run", "img", "--network=demo"], 1),
            (["run", "--rosetta", "img"], None),
            (["run", "--platform", "linux/amd64", "img"], None),
            (["create", "--platform=linux/amd64", "img"], None),
            (["run", "--arch", "amd64", "img"], None),
            (["run", "-a=amd64", "img"], None),
            (["run", "--platform=linux/arm64", "img", "--rosetta"], 1),
            (["run", "img", "--runtime-info"], 1),
            (["--debug", "run", "--rm", "img", "--runtime", "app"], 2),
            (["create", "-e", "X=two words", "img"], 1),
            (["run", "-e=FOO=bar", "img", "--runtime", "app"], 1),
            (["create", "-v=/dir:/dir", "img", "--runtime=app"], 1),
            (["run", "-e=FOO=bar", "--runtime", "custom", "img"], None),
            (["run", "--name", "demo", "--runtime=apple", "img"], None),
            (["create", "--runtime", "custom", "img"], None),
            (["run", "-it", "-v", "/dir:/dir", "--runtime=apple", "img"], None),
            (["run", "--label", "--runtime", "img", "--runtime"], 1),
            (["run", "--", "img", "--runtime=app"], 1),
            (["compose", "up"], None),
        ]:
            with self.subTest(tokens=tokens):
                expected = tokens.copy()
                if position:
                    expected[position:position] = [
                        "--runtime",
                        "container-krun-runtime",
                    ]
                self.assertEqual(
                    self.invoke(*args, *tokens).stdout.splitlines(), expected
                )

    def test_tart_rejects_gui_login(self):
        self.stub("uname", "echo Darwin")
        self.stub("id", "if [[ $1 == -un ]]; then echo admin; else echo 501; fi")
        self.stub("launchctl", "[[ $1 == print && $2 == gui/501 ]]")
        self.stub("sudo", "exit 42")
        result = self.invoke(
            "bash",
            ROOT / "test/macos-guest.sh",
            REPO="example/config",
            BRANCH="feature/mac",
            host="sample",
            check=False,
        )
        self.assertEqual(result.returncode, 1)
        self.assertIn("GUI session", result.stderr)

    def test_tart_bootstrap_lifecycle(self):
        self.invoke("git", "init", "-q", "-b", "feature/mac")
        self.invoke(
            "git", "remote", "add", "origin", "https://github.com/example/config"
        )
        self.invoke(
            "git",
            "-c",
            "user.name=Tester",
            "-c",
            "user.email=test@example.com",
            "commit",
            "--allow-empty",
            "-qm",
            "fixture",
        )
        self.invoke("git", "update-ref", "refs/remotes/origin/feature/mac", "HEAD")
        (self.home / "test").symlink_to(ROOT / "test")
        (self.home / "bootstrap.sh").symlink_to(ROOT / "bootstrap.sh")
        self.stub("uname", "if [[ $1 == -s ]]; then echo Darwin; else echo arm64; fi")
        self.stub("uuidgen", "echo TEST")
        self.stub("ssh-keygen", 'touch "${!#}" "${!#}.pub"')
        self.stub(
            "tart",
            """echo "$1" >> "$HOME/events"
case $1 in
  run) echo $$ > "$HOME/pid"; exec sleep 12 ;;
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
        for status in (0, 42):
            events = self.home / "events"
            events.write_text("")
            result = self.invoke(
                "bash",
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
            guest = (self.home / "guest").read_text()
            self.assertIn("REPO=example/config BRANCH=feature/mac", guest)
            self.assertIn("host=sample", guest)
            self.invoke("bash", "-n", "guest")

    def test_container_cleanup_and_status(self):
        self.stub("uuidgen", "echo EXAMPLE-ID")
        self.stub(
            "container",
            """echo "$*" >> "$HOME/calls"
case "$1" in
  run) touch "$HOME/ready"
       for _ in {1..120}; do
         [[ ! -e "$HOME/stopped" ]] || exit 0
         sleep 0.05
       done
       touch "$HOME/expired"
       exit 1 ;;
  exec) test -f "$HOME/ready" ;;
  stop|delete) [[ "$CLEANUP" == ok ]] && touch "$HOME/stopped" ;;
esac""",
        )
        for status, cleanup in ((0, "ok"), (7, "ok"), (7, "fail")):
            with self.subTest(status=status, cleanup=cleanup):
                for name in ("ready", "stopped", "calls"):
                    (self.home / name).unlink(missing_ok=True)
                result = self.invoke(
                    "bash",
                    "-ec",
                    'source "$1"; scenario() { return "$RESULT"; }; with_test_container scenario',
                    "_",
                    ROOT / "test/with-container.sh",
                    RESULT=str(status),
                    CLEANUP=cleanup,
                    check=False,
                )
                self.assertEqual(result.returncode, status, result.stderr)
                calls = (self.home / "calls").read_text()
                self.assertIn("run --rm --name nix-test-example-id", calls)
                self.assertIn("stop nix-test-example-id", calls)
                self.assertFalse((self.home / "expired").exists())
                if cleanup == "fail":
                    self.assertIn("delete --force nix-test-example-id", calls)
                    self.assertIn("nix-test-example-id", result.stderr)
