# Module Reference

What each module provides and what it changes on activation. See
[Module Composition](../architecture/module-composition.md) for how they load.

## System Modules

### `modules/common/cache.json`

The substituters and public keys of the
[binary caches](../architecture/nix-toolchain.md#binary-caches). Both platforms'
system modules, the setup and deployment tasks and the cache refresh workflow
read this file, so a cache change needs only one edit. Each key must hold a
plain list of strings.

### `modules/darwin/config.nix`

Nix daemon settings for macOS: upstream Nix, the `nix-command` and `flakes`
features, the primary user as a trusted user, the shared binary caches, store
optimisation and weekly garbage collection. Unfree packages are allowed.

### `modules/darwin/host.nix`

Loads the account in `user.nix`, imports the macOS home configuration and
applies `home.nix` when present. The host's directory name also becomes the
computer name and the SMB name.

### `modules/darwin/work-mac.nix`

The optional work profile. It adds:

- Outlook, Teams and Cisco Secure Client in the Dock. It does not install them.
- Mosquitto from Homebrew
- the [Linux builder](../operations/linux-builder.md)
- [`home/darwin/work-mac.nix`](#homedarwinwork-macnix) for the user

### `modules/darwin/fonts.nix`

Fonts installed system-wide: Nerd Fonts (DejaVu Sans Mono, Fira Code, Meslo LG,
Symbols Only), Font Awesome, Montserrat and Material Design Icons.

### `modules/darwin/system.nix`

macOS defaults and the primary user (`system.primaryUser`):

- **Dock** -- autohide, [ordered app groups](../customization/per-host-overrides.md#dock-apps),
  hot corners. Dock items added by hand are replaced on activation.
- **Finder** -- list view, POSIX path in the title, file extensions, path and
  status bars
- **Input** -- tap to click, three-finger drag, Caps Lock as Escape
- **Screenshots** -- copied to the clipboard as PNG
- **Rectangle** -- window shortcuts, launch at login, hidden menu bar icon
- **Security** -- Touch ID and Apple Watch for `sudo`, no guest login
- **Time zone** -- `America/New_York`

Activation merges keyboard shortcuts into the user's settings by ID. It turns
off accessibility zoom, input source switching and the double-tap system
shortcut, and keeps the shortcuts for moving between Spaces and for Siri. Other
shortcuts set in System Settings survive.

The global `/etc/zshrc` leaves out completion and prompt setup, because Home
Manager and Oh My Zsh provide both.

### `modules/darwin/apps.nix`

Homebrew itself and its taps, brews, casks and Mac App Store apps. Activation
installs what is missing. It does not upgrade installed packages, and cleanup is
`none`, so manually installed packages stay. The list includes Apple Container,
Compose and the krun runtime.

### `modules/darwin/container.nix`

After Homebrew runs and before Home Manager starts Apple Container, activation
calls `modules/darwin/container-plugins.sh` as root to set up its plugins:

- It links Apple Container's own plugins at `libexec/container` in the Homebrew
  prefix. Its services do not start without them. The formula cannot create this
  link, because Homebrew's sandbox does not let it write to `libexec`.
- It links the Compose plugin if nothing exists at that path.
- It installs or updates the krun plugin as the primary user. It installs the
  plugin's network helper as root, with a `sudoers` rule that lets the user run
  only that helper.

Before it changes the helper, the script checks that the krun package is
complete, that root owns the directories of the helper and the `sudoers` rule and
no one else can write to them, and that the new rule is valid. It replaces an
installed file that has the wrong contents, owner or mode. If any of this fails,
activation prints a warning and the switch continues.

Compose and krun live in Homebrew's shared `libexec/container-plugins` directory.
Retry registration with `mise run nix:switch`. For manual krun setup, run
`container-krun-runtime-setup --prefix "$(brew --prefix)"` as your regular user.
After a runtime update, finish active jobs before restarting Apple Container with
`container system stop && container system start`.

### `modules/linux/system.nix`

system-manager configures the hostname, time zone, locale, Nix settings,
packages and user account on Ubuntu. The account gets passwordless `sudo`.

A service seeds the account's SSH keys from GitHub into
`/etc/ssh/authorized_keys.d` and keeps the last copy if GitHub is unavailable.
An SSH drop-in sets `AuthorizedKeysFile`. The host controls password
authentication and root login.

Activation stops if `/etc/sudoers` does not include `/etc/sudoers.d`, or if
`/etc/ssh/sshd_config` does not include `/etc/ssh/sshd_config.d/*.conf`.

## Home Manager Modules

Activation backs up an unmanaged file before it puts a managed one in its place.
macOS moves it to the same path under `~/.hm_bkup/` and adds a number to any
earlier backup there, such as `.~1~`. Linux renames it with the suffix `.hm_bak`.

### `home/common/default.nix`

The shared entry point. It imports the other modules in `home/common/` and
provides the `seedToml` argument for
[writable application settings](../architecture/module-composition.md#writable-application-settings).

### `home/common/core.nix`

Shared tools include `bat`, `eza`, `fzf`, `jq`, `ripgrep`, `yq`, `git-absorb`,
`git-trim` and the Bitwarden CLI. The module sets `VISUAL` and `EDITOR` to Helix.
It installs the [CLI helpers](../customization/shell-and-prompt.md#cli-helpers)
in `~/.local/bin`.

Edit `dotfiles/agents/AGENTS.md` for global Codex, Antigravity, and Claude Code
instructions. Home Manager installs it at `~/.agents/AGENTS.md`, appending
`dotfiles/agents/darwin.md` on macOS. It links `~/.codex/AGENTS.md` and
`~/.gemini/AGENTS.md` to the shared file. The Claude Code file at
`~/.claude/CLAUDE.md` imports it and adds the Claude-specific rules from
`dotfiles/claude/CLAUDE.md`. Claude and Orca retain control of
`~/.claude/settings.json`.

### `home/common/shell.nix`

Zsh with Oh My Zsh, autosuggestions, syntax highlighting, aliases and the
prompt. It loads the shared Zsh files in `home/common/zsh/`. See
[Shell & Prompt](../customization/shell-and-prompt.md).

### `home/common/git.nix`

Git uses `zdiff3` conflicts, rebases on pull and verifies SSH signatures. GitHub
URLs use SSH, and GitHub CLI supplies the credential helper.

Activation renames an existing `~/.gitconfig` to `~/.gitconfig.before_nix`. When
`~/.config/gh/config.yml` is missing, it asks `gh` to create a writable config
with SSH as its Git protocol. An existing file is left alone.

### `home/common/worktrunk.nix`

Installs Worktrunk with its
[Zsh integration](../customization/shell-and-prompt.md#git-workflow-tools).
Activation sets `skip-commit-generation-prompt` and
`skip-shell-integration-prompt` to `true` in
`$XDG_CONFIG_HOME/worktrunk/config.toml` (normally under `~/.config`) if they are
missing. It holds Worktrunk's `config.toml.lock` during the update, so a
concurrent save by a command that takes the lock is preserved.
`wt config update` does not take it, so do not run that during a switch.

### `home/common/herdr.nix`

Installs Herdr from nixpkgs and turns off onboarding. Its settings stay writable
so Herdr can save preferences.

### `home/common/mise.nix`

Mise configuration fragments in `~/.config/mise/conf.d/`: host-aware GitHub
credential lookup through the GitHub CLI, and the mise-managed CLI tools
(`uv`, `prek`, and `bd` from `aqua:gastownhall/beads`). Add new CLI tools here
when mise supports them.

### `home/common/helix.nix`

Helix editor: Ayu Mirage theme, relative line numbers, rulers at 100/120 chars.
Keybindings matching VSCode conventions. Language servers: harper-ls (grammar),
marksman, markdown-oxide, rumdl.

### `home/common/htop.nix`

htop with CPU, memory and swap meters on the left, tasks, load and uptime on the
right, and kernel threads hidden.

### `home/darwin.nix`

The macOS entry point. It imports the shared modules and the modules in
`home/darwin/`, except the work profile. It also enables user font configuration
and installs two Finder Quick Actions, which open a folder in Ghostty or cmux.

### `home/darwin/shell.nix`

The Homebrew environment and the Oh My Zsh `brew` and `macos` plugins. See
[Terminal Setup on macOS](../customization/shell-and-prompt.md#terminal-setup-on-macos).

### `home/darwin/git.nix`

Signs commits with SSH. The pager is `bat`, and `hunk pager` for `git diff` and
`git show`.

### `home/darwin/container.nix`

At login a launch agent runs `container system start --enable-kernel-install`.
The first start downloads the recommended kernel if none is configured.
Existing kernels are preserved.
Check `~/Library/Logs/container-system-start.log` for startup problems. In
`~/.config/container/config.toml`, Compose gets `idle-shutdown-seconds = 30`
under `[plugin.compose]` if absent. The module also adds the
[Zsh function](../customization/shell-and-prompt.md#apple-container-runtime)
that selects the runtime.

### `home/darwin/ghostty.nix`

Ghostty terminal: Ayu Mirage theme, DejaVu SansM Nerd Font size 16, quick
terminal panel (top, 35% height). Homebrew installs the app.

### `home/darwin/zed.nix`

Zed editor: package managed outside Nix, theme set to Ayu Mirage, VSCode keymap
with Helix mode, Copilot edit predictions, and custom keybindings matching
Helix.

### `home/darwin/ssh.nix`

Home Manager points SSH at the agent of the Bitwarden Desktop App Store app and
writes the generated settings to `~/.ssh/config.d/nix.conf`. Activation puts
`Include ~/.ssh/config.d/nix.conf` first in the writable `~/.ssh/config`,
outside any `Host` or `Match` block. A missing `~/.ssh` is created with mode
`0700`. An existing directory keeps its mode. If a different manager owns the file
through a symlink or makes it read-only, add the include there manually.

### `home/darwin/work-mac.nix`

User settings of the work profile: Azure CLI, directory aliases, SSH hosts, the
[`lab` function](../customization/shell-and-prompt.md#shell-functions) and the
personal Git email for repositories under `~/workspace/personal/`.

### `home/linux.nix`

The Linux entry point. It imports the shared modules, sets the home directory
and adds `btop`, `pstree`, `rlwrap` and `snitch`. Git uses Difftastic for diffs.
It enables the XDG base directories and adds the system-manager and Nix profile
directories to `PATH`.
