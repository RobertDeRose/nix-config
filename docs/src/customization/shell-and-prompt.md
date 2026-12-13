# Shell & Prompt

The shell configuration lives in `home/common/shell.nix` and provides a
consistent experience across macOS and Linux.

## Zsh

Zsh is the default shell with Home Manager-managed Oh My Zsh and these plugins:

- **Oh My Zsh `git`** -- the full Git alias/function set
- **Oh My Zsh `sudo`** -- `Esc Esc` toggles or edits a command as root
- **Oh My Zsh `colored-man-pages`**, `command-not-found`, `extract`, `safe-paste`, `z`, and `brew`
- **zsh-autosuggestions** -- fish-like history suggestions
- **zsh-syntax-highlighting** -- command syntax coloring

Zsh renders its own prompt. Home Manager configures mise, fzf and
Worktrunk separately from Oh My Zsh.

Interactive bindings and local overrides include the following.

- `Delete` performs forward delete instead of inserting `~`
- `Up` and `Down` search history by the current typed prefix
- `Ctrl-W` uses bash-style word boundaries
- `Tab` uses Zsh completion directly instead of Fzf's optional `**` wrapper
- `~/.zshrc.local` is sourced if present for machine-local shell experiments

Mise refreshes automatically when the working directory changes, rather than
launching a subprocess after every command. After editing an active mise
configuration in place, use `cd .` (or open a new shell) to apply it.

## Prompt

The native prompt in `shell.nix` includes these segments.

| Segment | What it displays |
|---------|-----------------|
| OS icon | macOS/Linux logo |
| User | Current user name |
| Directory | Current path (last 2 levels) |
| Git | Branch, staged/modified/untracked/conflict flags, ahead/behind, stashes |
| Duration | Command execution time (if at least 0.5 seconds) |
| Time | HH:MM format |

Home Manager installs [Starship](https://starship.rs) and the Maison theme.
Bash startup files are user-managed. For a Starship prompt in interactive
Bash, add `eval "$(starship init bash)"` to `~/.bashrc`.

## Aliases

Global aliases defined in `shell.nix`:

| Alias | Command | Notes |
|-------|---------|-------|
| `ls` | `eza` | Directory listing with icons |
| `cat`, `less` | `bat` | Syntax-highlighted pager |
| `gst`, `gd`, `ga`, `gc`... | git shortcuts | Common git operations |
| `up N` | shell function | Navigate up N directories |
| `..` | `up 1` | Move to the parent directory |

The `ls` function in `home/common/ls.zsh` translates BSD time sorting for
eza. Use `ls -lt` for newest first or `ls -ltr` for oldest first. Attached
values such as the ignore pattern in `ls -a -I.git` pass through unchanged.

Per-host aliases go in `hosts/<arch>-darwin/<hostname>/home.nix` or
`systems/<arch>-linux/<hostname>/home.nix` -- see
[Per-Host Overrides](./per-host-overrides.md).

## CLI Helpers

Home Manager installs the helpers from `files/scripts/`. The Bitwarden aliases
apply their output to the current shell.

| Script | Purpose |
|--------|---------|
| `rund` | Run a disposable Ubuntu container with the current directory mounted |
| `bw-unlock` | Zsh alias that unlocks the Bitwarden CLI vault for this shell |
| `bw-lock` | Zsh alias that locks the CLI vault and clears its session |

Shell functions defined in `shell.nix`:

| Function | Purpose |
|----------|---------|
| `lab <host>` | Open `ssh root@<host>`. If root doesn't accept your key yet, first log in as `service`, `su` to root (prompts for the root password), and append your public key to `/root/.ssh/authorized_keys` |
| `ggrep` | `git grep` excluding SVG, minified, and vendored assets |

`lab` takes the key from `ssh-add -L` (the Bitwarden SSH agent on macOS) and asks
which to use when the agent holds several. Set `LAB_SSH_PUBKEY` to a `.pub`
file to use that instead. After setup, the root connection uses the selected
public key. Its matching private key must be available to the SSH agent.

## Git Workflow Tools

Use `git trim` to remove merged or obsolete tracking branches. Worktrunk
provides `wt` and Zsh integration for managing worktrees. macOS uses the
Homebrew executable and caches the generated Zsh integration until the
binary changes. Linux uses the pinned Worktrunk flake package.

## Platform-Aware Behavior

The macOS Zsh function in `home/darwin/container.zsh` adds the krun runtime
to `container run` and `container create` if the plugin executable is present.
An explicit `--runtime` before the image wins. The wrapper leaves runtime
selection to Apple’s CLI for `--virtualization`, Rosetta, amd64 requests
(including `CONTAINER_DEFAULT_PLATFORM`), and named networks.

`--network none` still allows automatic krun selection. To use krun with
a named network, verify it uses `container-network-vmnet` in NAT mode with
`variant=allocationOnly`, then pass `--runtime container-krun-runtime`.

Arguments after the image belong to the application. A missing plugin leaves
the CLI default in effect. Use `command container` to bypass the function.
Bash tasks and `rund` call the executable directly.

- macOS adds `/opt/homebrew/bin` and `/opt/homebrew/sbin` to `$PATH`
- `Esc Esc` uses the Oh My Zsh sudo widget
- `mise activate zsh` is loaded when available, with environment refreshes on directory changes
- Ghostty shell integration is sourced manually (workaround for cmux)
- The filtered Git grep helper is `ggrep` (Oh My Zsh owns `gg`)

Home Manager owns `~/.zshrc`. Keep it out of Maison’s mise dotfile mapping.
