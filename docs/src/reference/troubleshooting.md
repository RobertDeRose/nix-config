# Troubleshooting

## Common Issues

### Unexpected files in `/etc` on the first switch

The first switch on a Mac moves the installer's `/etc/nix/nix.conf`
and any `/etc/nix/nix.custom.conf` aside. If nix-darwin reports other
unexpected files in `/etc`, inspect each one. For files you want nix-darwin
to manage, rename each with a `.before-nix-darwin` suffix. A copy leaves the
original in the way.

```bash
sudo mv -n /etc/zshrc /etc/zshrc.before-nix-darwin
```

If that backup already exists, `mv -n` leaves the file in place. Rename the old
backup first, then run the command again.

Retry with `mise run activate <hostname>` once all reported conflicts are
resolved.

### Bootstrap stops with "Nix is installed but does not work"

A failed or interrupted Nix installation leaves its receipt behind. Remove the
partial installation, then bootstrap again. This deletes `/nix`, so use it only
if the installation never finished.

```bash
sudo /nix/nix-installer uninstall
```

### Font names don't match after update

Nerd Fonts v3 changed font naming conventions. If your terminal or editor
shows a fallback font:

| Old name (v2) | New name (v3) |
|---------------|---------------|
| `MesloLGS NF` | `MesloLGS Nerd Font` |
| `MesloLGS-NF-Regular` | `MesloLGSNF-Regular` |

Check the font name in your app's config and update it to the v3 name.

### Linux Builder won't start

Check the builder and the Apple Container runtime. If either is unhealthy,
run the repair command and test a build.

```bash
hb builder status
hb doctor runtime
hb builder repair
hb builder test
```

If the test fails, inspect the configuration and logs.

```bash
hb builder inspect
hb builder logs readiness
hb builder logs boot
hb builder logs idle
```

### `nix build` doesn't use the Linux builder

Nix can fetch cached outputs without contacting a builder. Use `hb builder test`
to exercise the [Linux builder](../operations/linux-builder.md) directly.

### Bitwarden SSH agent not working

The SSH agent config expects Bitwarden Desktop (Mac App Store version) to be
running. The socket path is:

```
~/Library/Containers/com.bitwarden.desktop/Data/.bitwarden-ssh-agent.sock
```

If using the non-App Store version, the path will be different.

### `mas` (Mac App Store CLI) errors

Activation runs `mas` from nixpkgs, not a copy from Homebrew. If App Store apps
fail to install, make sure you are signed in to the App Store. To get a newer
`mas`, run `mise run nix:up nixpkgs` and switch again.

### A removed Homebrew package is still installed

Activation never uninstalls Homebrew packages, including those removed from
this configuration. On the `PATH`, Homebrew's commands also come before those
from Nix, so an old formula hides a Nix package with the same command. Remove
it with `brew uninstall <name>`.

### Sudo prompts during `mise run nix:switch`

This is expected. The build runs as you, but activating a system needs root.
