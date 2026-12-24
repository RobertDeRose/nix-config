# macOS Guest Test

This test bootstraps a logged-out Mac over SSH in a disposable
[Tart](https://github.com/openai/tart) VM. It needs an Apple Silicon Mac with
enough space for the macOS image, the Nix store and Homebrew downloads. Like
the Linux bootstrap test, it
[uses the pushed branch](./testing.md#bootstrap-tests-use-the-pushed-branch).

```bash
brew install openai/tools/tart
mise run test:bootstrap:macos
```

The optional argument is a **new** host name, defaulting to `ci-bootstrap`.
An existing Mac profile would use a different account, so the test refuses
to reuse a host directory.

## What runs

1. Tart clones `ghcr.io/cirruslabs/macos-tahoe-base:latest` into a unique VM.
   The first download is about 27 GB. Tart caches the image between runs.
   The clone gets a 120 GB virtual disk.
2. The first boot uses the guest agent to authorize a temporary SSH key
   and disable automatic login. The host records the guest's SSH host key.
3. After a second boot, the task connects over SSH and checks that `admin`
   has no GUI session. It runs `bootstrap.sh` with real Nix installation,
   host scaffolding and activation. The guest wraps the Darwin template
   to omit App Store apps, which require a signed-in Apple account, and
   `tailscale-app`, whose installer fails in the logged-out VM. These
   exclusions apply only to the disposable host. Its Apple Container
   LaunchAgent uses the background `user` domain because there is no
   `gui` domain while the user is logged out.
4. The test verifies that the guest stayed logged out and that the active
   system matches the build result. It then switches a second time, because the
   steps that edit existing files do nothing on the first switch, and waits for
   Apple Container's services to answer.
5. It stops and deletes the clone and removes temporary keys on success
   or failure. If cleanup fails, inspect the printed VM name with `tart list`.

The test does not run containers, or exercise apps or keyboard shortcuts after
login. With no GUI session, `activateSettings` can log hotkey errors while
returning success. Homebrew also only warns when a post-install step fails, so
check whether anything depends on that step. The one for `container` always
fails here, and [`container-plugins.sh`](../reference/modules.md#modulesdarwincontainernix)
creates its link instead.

## Using another image

To use a pinned image, set `TART_MACOS_IMAGE` to a compatible base image.
It must have the Tart guest agent, initial automatic login as `admin`,
Remote Login, passwordless sudo, Git and no existing Nix installation.
The standard base already includes Homebrew and the Command Line Tools.
