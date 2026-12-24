"""Tests for the interactive Zsh wrappers."""

from support import ROOT, FixtureTestCase, zsh_function

LS = zsh_function(ROOT / "home/common/zsh/ls.zsh", "ls")
CONTAINER = zsh_function(ROOT / "home/darwin/container.zsh", "container")
PROMPT = ROOT / "home/common/zsh/prompt.zsh"
NAVIGATION = ROOT / "home/common/zsh/navigation.zsh"
KRUN = ["--runtime", "container-krun-runtime"]


class LsTest(FixtureTestCase):
    """Translate BSD ls sorting flags to eza."""

    def test_option_values(self):
        self.stub("eza", 'printf "%s\\n" "$@"')
        modified = "--sort=modified"
        reverse = "--reverse"
        for tokens, expected in [
            ([], []),
            (["-a", "-I.git"], ["-a", "-I.git"]),
            (["-screated"], ["-screated"]),
            (["-Fnever"], ["-Fnever"]),
            (["-t"], [modified, reverse]),
            (["-r"], [reverse]),
            # Long listings put the newest files last, next to the prompt.
            (["-l"], [modified, "-l"]),
            (["-la"], [modified, "-la"]),
            (["--long"], [modified, "--long"]),
            (["-lr"], [modified, reverse, "-l"]),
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
                    self.invoke(*LS, *tokens).stdout.splitlines(),
                    ["--icons=auto", "--git", *expected],
                )


class ContainerTest(FixtureTestCase):
    """Select the krun runtime only where it is safe to do so."""

    def setUp(self):
        super().setUp()
        self.stub("container", 'printf "%s\\n" "$@"')
        self.env["HOMEBREW_PREFIX"] = str(self.home)

    def _install_krun(self) -> None:
        """Put an executable krun runtime plugin in the fixture's prefix."""
        binary = (
            self.home
            / "libexec/container-plugins/container-krun-runtime/bin/container-krun-runtime"
        )
        binary.parent.mkdir(parents=True)
        binary.touch(mode=0o755)

    def test_missing_plugin_keeps_default_runtime(self):
        self.assertEqual(self.invoke(*CONTAINER, "run", "img").stdout, "run\nimg\n")

    def test_default_platform_keeps_default_runtime(self):
        self._install_krun()
        result = self.invoke(
            *CONTAINER, "run", "img", CONTAINER_DEFAULT_PLATFORM="linux/amd64"
        )
        self.assertEqual(result.stdout, "run\nimg\n")

    def test_image_platforms_select_runtime(self):
        self._install_krun()
        self.stub(
            "container",
            """
            if [[ $1 != image ]]; then
              printf "%s\\n" "$@"
              exit
            fi
            [[ $3 != missing ]] || exit 1
            jq -n --arg names "$3" \
              '[{variants: [$names / "," | .[] | {platform: {architecture: .}}]}]'
            """,
        )
        for default, image, krun in [
            ("", "amd64,unknown", False),
            ("", "amd64,arm64", True),
            ("", "arm64", True),
            ("", "missing", True),
            ("linux/arm64", "amd64", False),
            ("linux/amd64", "amd64,arm64", False),
        ]:
            for separator in ([], ["--"]):
                with self.subTest(default=default, image=image, separator=separator):
                    tokens = [*separator, image, "amd64"]
                    result = self.invoke(
                        *CONTAINER, "run", *tokens, CONTAINER_DEFAULT_PLATFORM=default
                    )
                    self.assertEqual(
                        result.stdout.splitlines(),
                        ["run", *(KRUN if krun else []), *tokens],
                    )

    def test_argument_boundaries(self):
        self._install_krun()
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
            (["run", "--arch", "x86-64", "img"], None),
            (["run", "--platform=linux/x86_64", "img"], None),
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
            (["run", "--detach", "-dit", "--rm", "--", "img"], 1),
            (["--debug", "run", "--rosetta", "img"], None),
            (["run", "--name", "", "img"], 1),
            (["compose", "up"], None),
        ]:
            with self.subTest(tokens=tokens):
                expected = tokens.copy()
                if position:
                    expected[position:position] = KRUN
                self.assertEqual(
                    self.invoke(*CONTAINER, *tokens).stdout.splitlines(), expected
                )

    def test_unknown_option_keeps_default_runtime(self):
        self._install_krun()
        for tokens in [
            ["run", "--new-flag", "img"],
            ["run", "--rm", "--new-option", "value", "img"],
            ["run", "--new-option=value", "img"],
            ["run", "--rm=true", "img"],
            ["run", "-z", "img"],
            ["run", "-itz", "img"],
            ["run", "-itv", "/dir:/dir", "img"],
            ["run", "-eNAME=value", "img"],
            ["--debug", "create", "--new-flag", "img"],
            ["run", "--help"],
            ["create", "--version"],
        ]:
            with self.subTest(tokens=tokens):
                self.assertEqual(
                    self.invoke(*CONTAINER, *tokens).stdout.splitlines(), tokens
                )


class PromptTest(FixtureTestCase):
    """Render the prompt from shell state."""

    def _render(self, setup: str = "true") -> str:
        """Render the prompt after a command.

        Args:
            setup: Zsh code whose exit status the prompt reports.

        Returns:
            The unexpanded PROMPT value.
        """
        script = (
            "typeset -gA __prompt_icons=(directory D duration T git_branch B"
            ' linux L macos M time C); source "$1"; eval "$2"; __prompt_precmd;'
            ' print -r -- "$PROMPT"'
        )
        return self.invoke("zsh", "-fc", script, "_", PROMPT, setup).stdout

    def test_exit_status_selects_color(self):
        self.assertIn("%F{150}$%f", self._render())
        self.assertIn("%F{210}$%f", self._render("(exit 3)"))

    def test_duration_only_after_slow_command(self):
        self.assertNotIn("%F{215}", self._render("__prompt_preexec"))
        slow = "__prompt_command_started=$((EPOCHREALTIME - 2))"
        self.assertRegex(self._render(slow), r"%F\{215\}T 2\.\ds%f")

    def test_git_segment(self):
        self.assertNotIn("%F{150}B", self._render())
        self.invoke("git", "init", "-qb", "main")
        self.commit()
        (self.home / "new").touch()
        self.assertIn("%F{150}B %1v%f %F{222}?%f", self._render())

    def test_branch_name_is_plain_text(self):
        self.invoke("git", "init", "-q")
        for branch in ("$(>ran)", "`>ran`", "$((ran=1))$HOME", "100%F{red}%n!"):
            self.invoke("git", "symbolic-ref", "HEAD", f"refs/heads/{branch}")
            # Oh My Zsh sets PROMPT_SUBST, and other code can turn it off.
            for option in ("prompt_subst", "no_prompt_subst"):
                with self.subTest(branch=branch, option=option):
                    script = (
                        f"setopt {option} prompt_bang; typeset -gA __prompt_icons;"
                        ' source "$1"; __prompt_precmd; print -P -- "$PROMPT"'
                    )
                    result = self.invoke("zsh", "-fc", script, "_", PROMPT)
                    self.assertIn(f" {branch}", result.stdout)
                    self.assertEqual(result.stderr, "")
                    self.assertFalse((self.home / "ran").exists())


class NavigationTest(FixtureTestCase):
    """Move up the directory tree."""

    def test_up(self):
        nested = self.home / "a/b/c"
        nested.mkdir(parents=True)
        script = 'source "$1"; cd "$2"; up; pwd; up 2; pwd'
        result = self.invoke("zsh", "-fc", script, "_", NAVIGATION, nested)
        self.assertEqual(
            result.stdout.splitlines(), [str(self.home / "a/b"), str(self.home)]
        )
