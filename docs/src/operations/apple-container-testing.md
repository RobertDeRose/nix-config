# Apple Container Testing

Run `bash test/run.sh` for local regression tests. They use temporary homes
and checkouts and require Nix. They do not start guests or activate systems.

The end-to-end tasks require Apple Container on an Apple Silicon Mac. They
build `test/Containerfile`, start a uniquely named Ubuntu guest with systemd
in the foreground using `--rm`, and stop it when the test finishes or fails.
If stopping and deleting the guest both fail, the task releases the attached
client, retries deletion and preserves the test result. Check the guest name
in the warning with `container list --all` to confirm cleanup.
The Bash tasks use the installed CLI directly, independent of the interactive
Zsh runtime selection.

## Bootstrap

```bash
mise run test:bootstrap
```

This test downloads `bootstrap.sh` from the current branch on the GitHub
`origin` and passes that repository and branch to the installer. Push the
branch before running it. Changes and commits that exist only locally are
excluded. The guest runs a real bootstrap as `tester`.

## Deployment

```bash
mise run test:deploy
```

This test stages a local copy and deploys to the disposable guest. It needs
an ARM Linux builder and the local `~/.ssh/id_ed25519` key pair. Only the
public key is copied into the guest. The test updates the local known-hosts
entry for the guest address.
