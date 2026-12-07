# Module Reference

Quick reference for what each module provides.

## System Modules

### `modules/common/cache.nix`

Shared binary cache/substituter data used by both Darwin and Linux system
config. Defines the cache URLs and trusted public keys in one place to avoid
drift between nix-darwin and system-manager.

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

Declarative package management: Homebrew taps, brews, casks, and Mac App Store
apps. CLI tools come from Home Manager, not system packages. GUI apps are casks.
Brews hold CLI tools that mise can't provide or that must live in Homebrew's
prefix, such as Apple's `container` CLI with the `container-compose-plugin` and
`container-krun-runtime` plugins. Cleanup is `none`, so manually installed
Homebrew packages stay. After installing or upgrading `container-krun-runtime`,
run `container-krun-runtime-setup` and restart Apple Container.

### `modules/linux/system.nix`

system-manager config for headless Ubuntu: hostname, timezone, locale, SSH
hardening (password auth disabled, root login disabled), GitHub-based SSH
authorized keys with caching, system packages, and user creation with zsh
shell.

## Home-Manager Modules

### `home/common/core.nix`

Cross-platform CLI tools including `bat`, `eza`, `fzf`, `jq`, `ripgrep`, `yq`,
`nmap`, `git-absorb`, `git-trim`, and repo helper scripts (`rund`). Sets Helix
as the default editor outside Zed-integrated terminals. Linux-only tools
(`btop`, `pstree`, `rlwrap`, `snitch`) live in `home/linux.nix`.

### `home/common/shell.nix`

Home Manager-managed Zsh with Oh My Zsh (`git`, `sudo`, and selected utility
plugins), autosuggestions, and syntax highlighting. A native Zsh prompt;
Starship with the Maison theme (`dotfiles/starship/maison.toml`) drives Bash
only. Navigation aliases, custom shell helpers (including `lab`), and
platform-aware PATH setup.

### `home/common/git.nix`

Git config with SSH commit signing (ed25519), `hunk pager` as diff/show pager on
macOS and difftastic on Linux, merge style zdiff3, pull rebase, and conditional
includes for per-workspace identity. GitHub CLI with credential helper.

### `home/common/mise.nix`

Mise configuration fragments in `~/.config/mise/conf.d/`: host-aware GitHub
credential lookup through the GitHub CLI, and the mise-managed CLI tools
(`uv`, `prek`, and `bd` from `aqua:gastownhall/beads`). Add new CLI tools here
when mise supports them.

### `home/common/helix.nix`

Helix editor: Ayu Mirage theme, relative line numbers, rulers at 100/120 chars.
Keybindings matching VSCode conventions. Language servers: harper-ls (grammar),
marksman, markdown-oxide, rumdl.

### `home/darwin/ghostty.nix`

Ghostty terminal (macOS only): Ayu Mirage theme, DejaVu SansM Nerd Font size 16,
quick terminal panel (top, 35% height). Package set to null (installed via
Homebrew).

### `home/darwin/zed.nix`

Zed editor config (macOS only): package managed outside Nix, theme set to Ayu
Mirage, VSCode keymap with Helix mode, Copilot edit predictions, and custom
keybindings matching Helix.

### `home/darwin/ssh.nix`

macOS SSH client using Bitwarden Desktop as the SSH agent. Configures
`IdentityAgent` to the Bitwarden sandbox socket path.
