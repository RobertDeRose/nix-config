# Project Structure

```
.
├── flake.nix                      # Entry point: flake-parts, easy-hosts, Linux host discovery
├── flake.lock                     # Pinned input revisions
├── bootstrap.sh                   # One-line bootstrap (curl | bash)
├── mise.toml                      # Development tools and one-line tasks
├── mise.lock                      # Pinned tool versions
├── hk.pkl                         # Git hook and lint config (Pkl language)
├── .editorconfig                  # Editor and shfmt settings
├── .gitignore
├── .shellcheckrc                  # ShellCheck settings
├── README.md
│
├── mise-tasks/                    # Longer tasks, one script each (nix/switch is nix:switch)
│   ├── activate                   # Used by bootstrap and nix:init
│   ├── add-host
│   ├── install-nix
│   ├── docs/                      # docs:build, docs:serve
│   ├── nix/                       # nix:switch, nix:deploy, nix:gc...
│   └── test/                      # test:bootstrap, test:deploy, test:image
│
├── scripts/
│   ├── lib.sh                     # Helpers shared by tasks, scripts, CI and tests
│   ├── switch-darwin.sh           # Build and activate this Mac
│   ├── switch-linux.sh            # Build and activate this Linux host
│   └── setup-remote-nix.sh        # First-time Nix setup, runs on the nix:deploy target
│
├── hosts/                         # macOS hosts (discovered by easy-hosts)
│   ├── .gitignore                 # Empty, keeps the directory without hosts
│   └── aarch64-darwin/
│       └── <hostname>/
│           ├── default.nix        # System config (required)
│           ├── user.nix           # Username, name, email, GitHub username
│           └── home.nix           # Per-host Home Manager overrides (optional)
│
├── systems/                       # Linux hosts (discovered by flake.nix)
│   ├── .gitignore                 # Empty, keeps the directory without hosts
│   └── <arch>-linux/              # aarch64 or x86_64
│       └── <hostname>/
│           ├── system.nix         # system-manager overrides (optional)
│           ├── user.nix           # Username, name, email, GitHub username
│           └── home.nix           # Per-host Home Manager overrides (optional)
│
├── templates/                     # Host templates (copied by add-host)
│   ├── darwin/
│   │   ├── default.nix
│   │   └── home.nix
│   └── linux/
│       ├── system.nix
│       └── home.nix
│
├── modules/                       # System-level modules
│   ├── common/
│   │   └── cache.json             # Binary cache URLs and public keys
│   ├── darwin/
│   │   ├── config.nix             # Nix daemon settings
│   │   ├── system.nix             # macOS defaults (Dock, Finder, trackpad...)
│   │   ├── fonts.nix              # System fonts
│   │   ├── apps.nix               # Homebrew and App Store catalog
│   │   ├── container.nix          # Runs container-plugins.sh on activation
│   │   ├── container-plugins.sh   # Registers the Compose and krun plugins
│   │   ├── host.nix               # Account and home wiring for each host
│   │   └── work-mac.nix           # Work profile
│   └── linux/
│       └── system.nix             # system-manager: SSH, users, packages
│
├── home/                          # Home Manager (user-level) modules
│   ├── darwin.nix                 # macOS entry point
│   ├── linux.nix                  # Linux entry point
│   ├── activation/                # Helpers for writable application config
│   │   ├── python.nix             # Python with tomlkit, also used by the tests
│   │   ├── seed-toml.nix          # The seedToml module argument
│   │   ├── seed_toml.py           # Fills in missing TOML keys
│   │   └── ssh-include.sh         # Keeps the generated SSH config included
│   ├── common/
│   │   ├── default.nix            # Imports all shared modules
│   │   ├── core.nix               # CLI tools
│   │   ├── git.nix                # Git and GitHub CLI
│   │   ├── helix.nix              # Helix editor
│   │   ├── herdr.nix              # Herdr preferences
│   │   ├── htop.nix               # htop
│   │   ├── mise.nix               # mise configuration
│   │   ├── shell.nix              # Zsh, aliases and prompt icons
│   │   ├── worktrunk.nix          # Worktrunk package and config
│   │   └── zsh/                   # Zsh code loaded by shell.nix
│   │       ├── editing.zsh        # Key bindings
│   │       ├── git.zsh            # ggrep
│   │       ├── ls.zsh             # ls through eza
│   │       ├── mise.zsh           # mise activation and completion
│   │       ├── navigation.zsh     # up
│   │       ├── prompt.zsh         # Prompt
│   │       ├── terminal.zsh       # Zed and Ghostty/cmux adjustments
│   │       └── zsh-z.zsh          # Directory tracking
│   └── darwin/
│       ├── container.nix          # Login agent and Compose settings
│       ├── container.zsh          # Runtime selection
│       ├── ghostty.nix            # Ghostty terminal
│       ├── ghostty.zsh            # Ghostty shell integration
│       ├── git.nix                # Commit signing and pagers
│       ├── shell.nix              # Homebrew environment
│       ├── manpath.zsh            # MANPATH and INFOPATH
│       ├── ssh.nix                # Bitwarden Desktop SSH agent
│       ├── zed.nix                # Zed editor
│       ├── work-mac.nix           # Work tools, SSH hosts and Git identity
│       └── lab.zsh                # lab
│
├── dotfiles/
│   ├── agents/
│   │   ├── AGENTS.md              # Shared Codex, Antigravity and Claude Code instructions
│   │   └── darwin.md              # macOS additions
│   └── claude/
│       └── CLAUDE.md              # Shared import and Claude Code rules
│
├── files/
│   ├── scripts/
│   │   ├── bw-lock                # Lock the Bitwarden CLI vault
│   │   ├── bw-unlock              # Unlock the Bitwarden CLI vault
│   │   └── rund                   # Run a disposable Ubuntu container
│   └── workflows/                 # Finder Quick Actions
│
├── test/
│   ├── run.sh                     # Runs the regression suite
│   ├── support.py                 # Shared test fixture
│   ├── test_*.py                  # Regression tests
│   ├── lib.sh                     # Helpers for the guest tests
│   ├── bootstrap-source.sh        # Finds the pushed branch to test
│   ├── with-container.sh          # Runs a disposable Linux guest
│   ├── Containerfile              # Linux guest image
│   ├── bootstrap-macos.sh         # Runs the disposable macOS guest
│   └── macos-guest.sh             # Runs inside the macOS guest
│
├── docs/                          # mdBook documentation (this site)
│   ├── book.toml
│   ├── theme/
│   └── src/
│
└── .github/
    ├── scripts/
    │   └── build-platform-targets.sh  # Builds the outputs that CI caches
    └── workflows/
        ├── ci.yml                 # Validate the configuration
        ├── hk.yml                 # Lint
        ├── cache-refresh.yml      # Update flake.lock and the binary cache
        └── docs.yml               # Publish this site to GitHub Pages
```

New task files need the executable bit. See [Task Reference](./tasks.md) for the
tasks and [Module Reference](./modules.md) for the modules.
