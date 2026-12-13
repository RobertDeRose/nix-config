# Troubleshooting

## Common Issues

### `darwin-rebuild switch` fails on first run

On the first switch, `activate` moves the installer’s `/etc/nix/nix.conf`
and any `/etc/nix/nix.custom.conf` aside. If nix-darwin reports other
unexpected files in `/etc`, inspect each one. For files you want nix-darwin
to manage, rename each with a `.before-nix-darwin` suffix, preserving any
existing backups. A copy leaves the original in the way. Retry with
`mise run activate <hostname>` once all reported conflicts are resolved.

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

`mas` is installed via Homebrew directly. If you see errors about Mac App
Store apps failing to install, ensure you are signed into the App Store and
that `mas` is up to date (`brew upgrade mas`).

### Sudo prompts during `darwin-rebuild switch`

`darwin-rebuild switch` requires root. Since the 25.05 nix-darwin release,
activation must be run as root:

```bash
sudo darwin-rebuild switch --flake .
```

The `mise run nix:switch` task handles this automatically.
