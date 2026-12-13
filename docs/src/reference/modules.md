# Module Reference

Quick reference for what each module provides.

## System Modules

### `modules/common/cache.nix`

Shared binary cache/substituter data used by both Darwin and Linux system
config. Defines the cache URLs and trusted public keys in one place to avoid
drift between nix-darwin and system-manager.

### `modules/darwin/host.nix` and `work-mac.nix`

The host module loads the account in `user.nix`, imports the Darwin home
configuration and applies `home.nix` when present. The optional work profile
adds Mosquitto, the [Linux builder](../operations/linux-builder.md) and
`home/darwin/work-mac.nix` for Azure CLI, SSH hosts and workspace settings.

### `modules/darwin/config.nix`

Nix daemon settings for nix-darwin hosts. Configures experimental features
(`nix-command`, `flakes`), trusted users, binary caches (from
`modules/common/cache.nix`), weekly garbage collection, and upstream Nix
selection on Darwin. Linux uses the same upstream Nix installer.

### `modules/darwin/fonts.nix`

Font packages installed system-wide: Nerd Fonts (DejaVu Sans Mono, Fira Code,
Meslo LG, Symbols Only), Font Awesome, and Material Design Icons.

### `modules/darwin/system.nix`

macOS system defaults: Dock (autohide, persistent apps, hot corners), Finder
(Posix path in title, list view, show extensions), Trackpad (tap-to-click,
three-finger drag), Keyboard (Caps Lock remapped to Escape), security
(TouchID + WatchID for sudo), timezone.

### `modules/darwin/apps.nix`

Homebrew installs taps, brews, casks and Mac App Store apps. Cleanup is
`none`, so manually installed packages stay. The package list includes Apple
Container, Compose, the krun runtime and Worktrunk.

### `modules/darwin/container.nix`

After Homebrew runs, activation registers the Compose plugin if its link is
missing. It also updates the krun plugin as the primary user and installs
the network helper as root. Activation checks the helper and sudoers paths
before reusing an existing installation. A registration failure prints a
warning and allows the switch to finish.

Both plugins live in Homebrew’s shared `libexec/container-plugins` directory.
Retry registration with `mise run nix:switch`. For manual krun setup, run
`container-krun-runtime-setup --prefix "$(brew --prefix)"` as your regular user.
After a runtime update, finish active jobs before restarting Apple Container with
`container system stop && container system start`.

### `modules/linux/system.nix`

system-manager configures the hostname, timezone, locale, packages and user
account on Ubuntu. It seeds and caches GitHub SSH public keys. The SSH
drop-in sets `AuthorizedKeysFile`. The host controls password authentication
and root login.

## Home Manager Modules

### `home/common/default.nix`

The shared entry point enables Worktrunk. Activation fills in missing
`skip-commit-generation-prompt` and `skip-shell-integration-prompt` keys with
`true` in `$XDG_CONFIG_HOME/worktrunk/config.toml` (normally under `~/.config`).

Activation holds Worktrunk’s `config.toml.lock` from the initial read through
replacement so a concurrent Worktrunk save is preserved. Compose runs without
this lock.

Worktrunk and Compose share `home/activation/seed_toml.py`. It fills missing
keys in the intended table and preserves comments and explicit values.
Activation leaves external symlinks and read-only files alone. Fix invalid
TOML before retrying a failed activation.

### `home/common/core.nix`

Shared tools include `bat`, `eza`, `fzf`, `jq`, `ripgrep`, `yq`, `git-absorb`
and `git-trim`. Home Manager installs `bw-lock`, `bw-unlock` and `rund` in
`~/.local/bin` and writes `~/.claude/CLAUDE.md` from the shared instructions
in `dotfiles/claude/CLAUDE.md`. Only macOS appends `dotfiles/claude/darwin.md`.
Claude and Orca retain control of `~/.claude/settings.json`. Linux-only
packages live in `home/linux.nix`.

### `home/common/shell.nix`

Zsh uses Oh My Zsh, a native prompt, autosuggestions and syntax highlighting.
See [Shell and Prompt](../customization/shell-and-prompt.md) for aliases,
helpers and optional Starship setup in Bash.

### `home/common/git.nix`

Git uses `zdiff3` and a conditional identity for personal workspaces. macOS
enables SSH commit signing and `hunk pager` for diff and show. Linux enables
Difftastic. GitHub CLI supplies the Git credential helper. When
`~/.config/gh/config.yml` is missing, activation asks `gh` to create a
writable config with SSH as its Git protocol. Existing files are left alone.

### `home/common/herdr.nix`

The Herdr module turns off onboarding and uses writable settings so Herdr
can save preferences.

### `home/common/mise.nix`

Mise configuration fragments in `~/.config/mise/conf.d/`: host-aware GitHub
credential lookup through the GitHub CLI, and the mise-managed CLI tools
(`uv`, `prek`, and `bd` from `aqua:gastownhall/beads`). Add new CLI tools here
when mise supports them.

### `home/common/helix.nix`

Helix editor: Ayu Mirage theme, relative line numbers, rulers at 100/120 chars.
Keybindings matching VSCode conventions. Language servers: harper-ls (grammar),
marksman, markdown-oxide, rumdl.

### `home/darwin/container.nix`

At login a launch agent runs `container system start --enable-kernel-install`.
The first start downloads the recommended kernel if none is configured.
Existing kernels are preserved.
Check `~/Library/Logs/container-system-start.log` for startup problems. In
`~/.config/container/config.toml`, Compose gets `idle-shutdown-seconds = 30`
under `[plugin.compose]` if absent. See the
[interactive Zsh wrapper](../customization/shell-and-prompt.md#platform-aware-behavior)
for runtime selection.

### `home/darwin/ghostty.nix`

Ghostty terminal (macOS only): Ayu Mirage theme, DejaVu SansM Nerd Font size 16,
quick terminal panel (top, 35% height). Package set to null (installed via
Homebrew).

### `home/darwin/zed.nix`

Zed editor config (macOS only): package managed outside Nix, theme set to Ayu
Mirage, VSCode keymap with Helix mode, Copilot edit predictions, and custom
keybindings matching Helix.

### `home/darwin/ssh.nix`

Home Manager points SSH at the Bitwarden Desktop App Store agent and
writes the generated settings to `~/.ssh/config.d/nix.conf`. Activation puts
`Include ~/.ssh/config.d/nix.conf` first in the writable `~/.ssh/config`,
outside any `Host` or `Match` block. If a different manager owns the file
through a symlink or makes it read-only, add the include there manually.
