# nix-config

My reproducible system configuration using [Nix flakes](https://nixos.wiki/wiki/Flakes),
[nix-darwin](https://github.com/LnL7/nix-darwin), [system-manager](https://github.com/numtide/system-manager),
and [home-manager](https://github.com/nix-community/home-manager).

Built on [flake-parts](https://flake.parts) with [easy-hosts](https://github.com/tgirlcloud/easy-hosts)
for macOS host discovery. Non-NixOS Linux hosts are managed separately with `system-manager`.

Works on **macOS (Apple Silicon)** and **Ubuntu Linux (headless servers)**.
Tasks are managed with [mise](https://mise.jdx.dev). The bootstrap script installs prerequisites,
then delegates to mise for Nix installation, host creation, and activation.

---

## Bootstrapping a New Machine

Run this on a fresh machine to install prerequisites, clone the repository, install Nix,
create any missing host files and activate the configuration.

```bash
curl -sSfL https://raw.githubusercontent.com/RobertDeRose/nix-config/main/bootstrap.sh | bash -s -- my-host
```

Or if you've already cloned the repo:

```bash
./bootstrap.sh my-host
```

Replace `my-host` with the desired short hostname. In a fork, set
`REPO=owner/repository` on the bootstrap command so it selects your checkout.
Bootstrap can switch to a host branch when creating a new host.

### What it does

#### macOS

1. Installs Xcode Command Line Tools (if missing)
2. Reuses a matching checkout or clones to `~/workspace/personal/nix-config` by default
3. Installs mise and upstream Nix if missing
4. Creates `hosts/<arch>-darwin/<hostname>/` from the Darwin template (skipped if the host is already
   committed)
5. Builds and activates the nix-darwin configuration, including Homebrew via `nix-homebrew`

Sign in to the Mac App Store first, and unlock Bitwarden with its SSH agent enabled before committing
or pushing. See [Bootstrapping](docs/src/operations/bootstrapping.md).

#### Headless Ubuntu

1. Clones this repo (if not already inside it)
2. Installs mise and upstream Nix if missing
3. Scaffolds the host under `systems/<arch>-linux/` if needed, then checks that the managed
   account exists and its home matches Home Manager
4. Builds and activates the system-manager configuration
5. Builds and activates the Linux home-manager configuration

---

## Repository Structure

| Path | Purpose |
|---|---|
| `flake.nix` | Flake inputs, host discovery and platform outputs |
| `bootstrap.sh` and `mise.toml` | Initial setup and day-to-day tasks |
| `hosts/aarch64-darwin/` | Apple Silicon Macs |
| `systems/{aarch64,x86_64}-linux/` | Headless Linux machines |
| `templates/` | Starter files for new hosts |
| `modules/` | Shared and platform-specific system settings |
| `home/` | Home Manager modules and activation helpers |
| `dotfiles/` and `files/` | Managed configuration files, utilities and Finder actions |
| `scripts/` and `test/` | Linux activation and regression tests |

See [Project Structure](docs/src/reference/project-structure.md) for the full tree and
[Module Reference](docs/src/reference/modules.md) for what changes on activation.

---

## Day-to-Day Commands

Use `mise run <task>` to run tasks defined in `mise.toml`. See the [task reference](docs/src/reference/tasks.md).

```bash
# List public tasks
mise tasks

# Apply config on the current machine (auto-detects hostname + platform)
mise run nix:switch

# Debug a failing activation with verbose output and Nix traces
mise run nix:debug

# Dry-run the current host build, or a specific flake target
mise run nix:dry-run
mise run nix:dry-run .#systemConfigs.<host>

# Install and use hk hooks/checks
hk install --mise
hk check -a

# Run isolated regression tests
bash test/run.sh

# Test the pushed branch in a disposable guest on Apple Silicon
mise run test:bootstrap        # Linux via Apple Container
mise run test:bootstrap:macos  # macOS via Tart

# Update all flake inputs, or one input
mise run nix:up
mise run nix:up nixpkgs

# Garbage-collect old generations/store paths
mise run nix:gc
mise run nix:clean

# Format Nix files
mise run nix:fmt

# Build docs
mise run docs:build
```

---

## Adding a New Host

Adding a host requires **no flake.nix editing**. Darwin hosts are auto-discovered from `hosts/` by
easy-hosts. Linux hosts are discovered by the custom flake logic from `systems/*-linux/` so they do
not get interpreted as NixOS hosts by easy-hosts.

### Quick way (from any machine with mise)

```bash
mise run add-host <hostname> [os] [arch] \
  --user <username> \
  --fullname "Full Name" \
  --email user@example.com \
  --github githubUsername
```

Use `darwin aarch64`, `linux aarch64`, or `linux x86_64`. Omitted values default to the current
machine. Pass both values for another platform. The task reads user metadata from the current account
and Git settings, then prompts for any missing fields.

### Manual way

1. Copy a template directory:
   ```bash
   # macOS Apple Silicon
   mkdir -p hosts/aarch64-darwin/<hostname>
   cp templates/darwin/* hosts/aarch64-darwin/<hostname>/

   # Ubuntu ARM
   mkdir -p systems/aarch64-linux/<hostname>
   cp templates/linux/* systems/aarch64-linux/<hostname>/
   ```
2. Add `user.nix` in the host directory with `username`, `fullname`, `useremail`, and `githubUsername`.
3. Stage the new host directory with `git add` so the flake can read it. Commit the host files.
4. Run `./bootstrap.sh <hostname>` on the target machine.

---

## Notes

- **`flake.lock` is committed** — this pins all inputs for reproducible builds. Run `mise run nix:up` to update.
- **Homebrew** is macOS-only. The init path installs it automatically on a fresh machine.
- **Linux system config** is managed via [system-manager](https://github.com/numtide/system-manager) — packages, services, users, SSH, sudoers, hostname, locale, and timezone.
- **Linux user config** is managed via home-manager in `home/linux.nix`.
- Darwin host directories live under `hosts/<arch>-darwin/<hostname>/`.
- Linux host directories live under `systems/<arch>-linux/<hostname>/`.
- Optional per-host home-manager overrides can be added as `home.nix` inside a host directory.
- Cross-platform CLI tools live in `home/common/core.nix`.
- Platform-specific shell behavior in `home/common/shell.nix` is guarded with `pkgs.stdenv.hostPlatform.isDarwin` or `pkgs.stdenv.hostPlatform.isLinux`.

### Git Hooks (hk)

- This repo uses [`hk`](https://hk.jdx.dev/) for pre-commit and manual checks.
- `mise.toml` is the source of truth for hk tooling and environment (`HK_MISE=1`).
- Hooks auto-install via mise postinstall (`hk install --mise`).
- You can also install manually once per clone: `hk install --mise`.
- `hk` configuration lives in `hk.pkl` and uses builtins for formatting, shell and workflow checks, and file hygiene. It excludes `mise.toml`. See [Git Hooks](docs/src/reference/git-hooks.md).

---

## Learning Resources

- [NixOS & Flakes Book](https://github.com/ryan4yin/nixos-and-flakes-book)
- [flake-parts](https://flake.parts)
- [easy-hosts](https://flake.parts/options/easy-hosts.html)
- [nix-darwin options](https://daiderd.com/nix-darwin/manual/index.html)
- [home-manager options](https://nix-community.github.io/home-manager/options.html)
- [system-manager docs](https://system-manager.net/)
- [mise tasks docs](https://mise.jdx.dev/tasks/)
