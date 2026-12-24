# Bootstrapping

Bootstrap supports Apple Silicon Macs and ARM64 or x86-64 Ubuntu hosts.
It checks the platform before installing prerequisites or cloning the
repository. Direct `mise run nix:init` calls check before installing Nix.

## One-Liner

```bash
curl -sSfL https://raw.githubusercontent.com/RobertDeRose/nix-config/main/bootstrap.sh | bash -s -- my-host
```

Replace `my-host` with the short hostname. If omitted, it defaults to
`hostname -s`. On a new Mac the factory hostname rarely matches the desired
host directory, so pass the name explicitly.

Environment overrides:

| Variable | Default | Purpose |
|----------|---------|---------|
| `REPO` | `RobertDeRose/nix-config` | GitHub repo to clone |
| `BRANCH` | `main` | Initial clone branch. Only an explicit override constrains an existing checkout. |
| `NIX_CONFIG_DIR` | `~/workspace/personal/nix-config` | Clone location |

Use the same repository and revision for the download and the clone. For
example, to use your fork from a local checkout or from the web, replace
`example` and `my-host` below.

```bash
REPO=example/nix-config ./bootstrap.sh my-host

curl -sSfL https://raw.githubusercontent.com/example/nix-config/main/bootstrap.sh |
  REPO=example/nix-config BRANCH=main bash -s -- my-host
```

## Before You Start (macOS)

- **Sign in to the Mac App Store.** Activation installs Bitwarden and other
  `masApps` through `mas`, which needs an App Store session. Without it the
  Homebrew bundle step can fail.
- **Pick the host directory.** `add-host` leaves an existing, committed host
  directory untouched. To replace a Mac with a new one that should share its
  settings, copy `hosts/<arch>-darwin/<old>/` to `hosts/<arch>-darwin/<new>/`,
  update `user.nix` for the new account, then commit and push it before
  bootstrapping. If it is not on `main`, set `BRANCH`. A hostname with no
  directory in the clone gets the basic Darwin template.

## What It Does

### macOS

1. Installs **Xcode Command Line Tools** (if missing). If `softwareupdate`
   offers none, it stops: run `xcode-select --install`, then bootstrap again
2. Uses the current checkout if its GitHub `origin` matches `REPO` over HTTPS
   or SSH. Otherwise it looks in `NIX_CONFIG_DIR`, cloning there if needed.
   A mismatched origin at that path or a conflicting explicit `BRANCH` stops
   bootstrap before scaffolding
3. Installs **mise** and the `mise-nix` plugin (if missing), then runs
   `mise run nix:init <hostname>`
4. Installs **upstream Nix** (if missing) with the official `nix-installer`
5. Runs `add-host`: if `hosts/aarch64-darwin/<hostname>/user.nix` is committed,
   it does nothing. Otherwise it switches to a `host/<hostname>` branch, copies
   the darwin template, writes `user.nix` (prompting for missing git identity),
   and commits the new host
6. Runs `activate`, which builds the system, moves the installer's
   `/etc/nix/nix.conf` aside, and runs `darwin-rebuild switch`
7. `nix-homebrew` installs and manages Homebrew during activation

### Linux (Ubuntu headless)

1. Installs `git` (if missing) and clones the repo as above
2. Installs mise and runs `mise run nix:init <hostname>`
3. Installs **upstream Nix** (if missing) using the official `nix-installer`
4. Creates `systems/<arch>-linux/<hostname>/` from the linux template (unless
   it is already committed), asking for the
   [GitHub account](../customization/adding-a-host.md) whose SSH keys can log
   in. To bootstrap without a terminal, set `user.name`, `user.email` and
   `github.user` with `git config --global` first. Linux usernames must be
   lowercase POSIX names, and not `root`
5. Checks that the activating account (`HOME_MANAGER_USER`, defaulting to
   the caller) already exists and matches the evaluated Home Manager username
   and home directory. If not, it stops before switching either configuration
6. Builds and activates **system-manager** configuration
7. Builds and activates **home-manager** configuration

## After Bootstrap (macOS)

After the first switch, darwin git config signs every commit with an SSH key
from the Bitwarden SSH agent and rewrites `https://github.com/` remotes to SSH.
Before committing or pushing (including `git push -u origin host/<hostname>`):

1. Open Bitwarden, sign in, and unlock it.
2. Enable the SSH agent in Bitwarden's settings.
3. Confirm `ssh -T git@github.com` succeeds.

From then on, apply changes with the
[day-to-day commands](./day-to-day.md). If the first activation stopped with
"Unexpected files in /etc", see
[Troubleshooting](../reference/troubleshooting.md#unexpected-files-in-etc-on-the-first-switch).

## CI Mode

Set `CI=true` to select evaluation mode. Bootstrap can still install
prerequisites and stage new host files. `add-host`
skips the branch, prompts and commit. `activate` evaluates the configuration
without building or switching it.

```bash
CI=true ./bootstrap.sh ci-bootstrap
```

GitHub Actions sets `CI=true` automatically. The validation job sets `REPO`
to the workflow repository and requires the checked-out workspace, including
when HEAD is detached. Omitting `CI=true` locally allows real commits and
activation, even for a host called `ci-bootstrap`.
