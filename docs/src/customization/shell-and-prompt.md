# Shell & Prompt

`home/common/shell.nix` configures Zsh on macOS and Linux and loads the shared
functions and key bindings from `home/common/zsh/`. macOS additions live in
`home/darwin/`.

## Zsh

Zsh is the default shell, with Oh My Zsh managed by Home Manager and these
plugins:

- **Oh My Zsh `git`** -- the full Git alias/function set
- **Oh My Zsh `sudo`** -- `Esc Esc` toggles or edits a command as root
- **Oh My Zsh `colored-man-pages`**, `command-not-found`, `extract`, `safe-paste` and `z`
- **Oh My Zsh `brew` and `macos`** -- macOS only
- **zsh-autosuggestions** -- fish-like history suggestions
- **zsh-syntax-highlighting** -- command syntax coloring

Interactive bindings and local overrides include the following.

- `Delete` performs forward delete instead of inserting `~`
- `Up` and `Down` search history by the current typed prefix
- `Ctrl-W` uses bash-style word boundaries
- `Tab` uses Zsh completion directly instead of Fzf's optional `**` wrapper
- `~/.zshrc.local` is sourced if present for machine-local shell experiments

Home Manager owns `~/.zshrc`, so put local changes in `~/.zshrc.local`.

Mise refreshes automatically when the working directory changes, rather than
launching a subprocess after every command. After editing an active mise
configuration in place, use `cd .` (or open a new shell) to apply it.

`VISUAL` and `EDITOR` are `hx`, or `zed --wait` inside Zed's terminal. Git uses
them too.

## Prompt

The prompt is written in Zsh, in `home/common/zsh/prompt.zsh`. Its icons are
defined in `shell.nix`. It shows these segments.

| Segment | What it displays |
|---------|-----------------|
| OS icon | macOS/Linux logo |
| User | Current user name |
| Directory | Current path (last 2 levels) |
| Git | Branch, staged/modified/untracked/conflict flags, ahead/behind, stashes |
| Duration | Command execution time (if at least 0.5 seconds) |
| Time | HH:MM format |

The `$` at the end is red after a failed command.

Oh My Zsh turns on `PROMPT_SUBST`, so Zsh runs any command substitution in the
prompt string. Keep external text such as branch names out of `PROMPT`: store it
in `psvar` and refer to it with `%1v`.

## Aliases

`shell.nix` defines these aliases:

| Alias | Command |
|-------|---------|
| `ll` | `ls -l` |
| `la` | `ls -a` |
| `lla` | `ls -la` |
| `lt` | `eza --tree` with icons and Git status |
| `cat`, `less` | `bat`, with syntax highlighting |
| `bw-unlock`, `bw-lock` | [Bitwarden helpers](#cli-helpers) |

`..` runs `up 1`, using the [`up` function](#shell-functions). Git shortcuts
such as `gst`, `gd`, `ga` and `gc` come from the Oh My Zsh `git` plugin.

Per-host aliases go in the host's `home.nix`. See
[Per-Host Overrides](./per-host-overrides.md#user-settings).

## Listing Files

`ls` is a function in `home/common/zsh/ls.zsh` that runs `eza` with icons and Git
status. It accepts the BSD time and reverse flags:

| Command | Order |
|---------|-------|
| `ls` | By name |
| `ls -l`, `ll`, `ls --long` | By modified time, oldest first |
| `ls -t`, `ls -lt` | By modified time, newest first |

Long listings put the newest files last, next to the prompt. This differs from
BSD `ls -l`, which sorts by name. Add `--sort=name` to sort a long listing by
name. `-r` or `--reverse` reverses any of these orders. All other options go to
`eza` unchanged.

## CLI Helpers

Home Manager installs the scripts from `files/scripts/` in `~/.local/bin`. The
Bitwarden aliases apply the script's output to the current shell.

| Command | Purpose |
|--------|---------|
| `rund` | Run a disposable Ubuntu container with the current directory mounted |
| `bw-unlock` | Unlock the Bitwarden CLI vault for this shell |
| `bw-lock` | Lock the CLI vault and clear its session |

## Shell Functions

| Function | Purpose |
|----------|---------|
| `up [N]` | Go up N directories, one by default |
| `ggrep` | `git grep` excluding SVG, minified, and vendored assets |
| `lab <host>` | Open `ssh root@<host>` (work Macs only) |

If root on the lab host doesn't accept your key yet, `lab` first logs in as
`service`, runs `su` (which prompts for the root password) and appends your
public key to `/root/.ssh/authorized_keys`.

`lab` takes the key from `ssh-add -L` (the Bitwarden SSH agent on macOS) and asks
which to use when the agent holds several. Set `LAB_SSH_PUBKEY` to a `.pub`
file to use that instead. After setup, the root connection uses the selected
public key. Its matching private key must be available to the SSH agent.

## Git Workflow Tools

Use `git trim` to remove merged or obsolete tracking branches. Worktrunk
provides `wt` and Zsh integration for managing worktrees. Both platforms use the
Worktrunk package from nixpkgs. Its Zsh integration is generated when the
configuration is built, so `wt` does not run at shell startup. The `wt` shell
function runs that same package even if another `wt` comes first on `PATH`. Set
`WORKTRUNK_BIN` to use a different executable.

## Apple Container Runtime

On macOS, the Zsh function in `home/darwin/container.zsh` adds the krun runtime
to `container run` and `container create` if the plugin executable is present.
It leaves the choice of runtime to Apple's CLI when the options before the image
include:

- an explicit `--runtime`, `--virtualization` or `--rosetta`
- an amd64 platform (also when set by `CONTAINER_DEFAULT_PLATFORM`)
- a named network
- an option that the function does not know

It does the same for a downloaded image that has no arm64 version. It cannot
check an image that is not downloaded yet. If that image is amd64-only, krun
reports that it does not support Rosetta after the download. Run the command
again, or pass `--platform linux/amd64` the first time.

Unknown options are usually ones added by newer CLI versions. To use krun with
them, add them to the option lists in `container.zsh`, or pass
`--runtime container-krun-runtime` yourself.

`--network none` still allows automatic krun selection. To use krun with
a named network, verify it uses `container-network-vmnet` in NAT mode with
`variant=allocationOnly`, then pass `--runtime container-krun-runtime`.

Arguments after the image belong to the application. Use `command container` to
bypass the function. Bash tasks and `rund` call the executable directly.

## Terminal Setup on macOS

- Homebrew's directories are added to `PATH`, `MANPATH` and `INFOPATH` without
  running `brew` in each shell.
- Ghostty's shell integration is sourced by `home/darwin/ghostty.zsh`, because
  cmux keeps those files in a different location.
