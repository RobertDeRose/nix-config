# Testing

| Command | What it tests | Needs |
|---------|---------------|-------|
| `mise run test` | Scripts, tasks, activation helpers and shell functions | Nix |
| `mise run test:bootstrap` | A real bootstrap in an Ubuntu guest | Apple Silicon, Apple Container |
| `mise run test:deploy` | A real `nix:deploy` to an Ubuntu guest | Apple Silicon, Apple Container, an ARM Linux builder |
| `mise run test:bootstrap:macos` | [A real bootstrap in a macOS guest](./tart-testing.md) | Apple Silicon, Tart |

[CI](../reference/ci.md) runs the first one, but none of the guest tests.

## Regression suite

`mise run test` runs `test/run.sh`, which also works directly with Bash when
mise is missing. It takes its Python and Zsh from the flake's nixpkgs. The
tests in `test/test_*.py` stub system commands and use temporary homes and
checkouts, so they never start guests or activate a system. Some run only on
macOS.

## Bootstrap tests use the pushed branch

Both bootstrap tests download the current branch from GitHub, so the
repository must be public. Push the branch before running them: they stop if
`origin` doesn't have it, and warn about local changes and unpushed commits,
which they don't test.

## Linux guests

The Linux tests build `test/Containerfile` and start a uniquely named Ubuntu
guest with systemd. The guest gets all capabilities and an unmasked `/proc`:
systemd needs the capabilities to boot, and Nix needs `/proc` to sandbox
builds. These tasks call the installed `container` CLI directly, so the
runtime selection in interactive Zsh doesn't apply.

The guest runs in the foreground with `--rm` and is stopped when the test
finishes or fails. If a warning says that it could not be stopped or deleted,
look for its name in `container list --all`.

### Bootstrap

`mise run test:bootstrap [hostname]` downloads `bootstrap.sh` and runs it as
the user `tester`, including activation.

### Deployment

`mise run test:deploy` deploys a staged copy of the working tree, including
local changes, to a temporary host configuration. The guest starts without
Nix, so the test also covers the first-time setup in
[Remote Deployment](./remote-deployment.md).

It needs the `~/.ssh/id_ed25519` key pair, of which only the public key is
copied into the guest, and an ARM Linux builder such as the
[Linux Builder](./linux-builder.md). It replaces the entry for the guest's
address in `~/.ssh/known_hosts`.

Run it from a terminal. system-manager asks for a sudo password, which the
guest ignores, so press Enter.
