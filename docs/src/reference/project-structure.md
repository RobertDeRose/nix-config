# Project Structure

```
.
├── flake.nix                  # Entry point — flake-parts + easy-hosts
├── flake.lock                 # Pinned input revisions
├── mise.toml                  # Task runner
├── bootstrap.sh               # One-liner bootstrap (curl | bash)
├── hk.pkl                     # Pre-commit hook config (Pkl language)
│
├── scripts/switch-linux.sh    # Shared local Linux activation
├── test/                      # Regression suite and disposable Linux and macOS guests
├── dotfiles/
│   ├── claude/                # Shared and macOS-only Claude instructions
│   └── starship/maison.toml   # Starship prompt settings
│
├── hosts/                     # macOS hosts (auto-discovered by easy-hosts)
│   └── aarch64-darwin/
│       └── <hostname>/
│           ├── default.nix    # System config (required)
│           ├── user.nix       # Username, name, email, GitHub username
│           └── home.nix       # Per-host HM overrides (optional)
│
├── systems/                   # Linux hosts (custom discovery in flake.nix)
│   ├── x86_64-linux/
│   │   └── <hostname>/
│   │       ├── system.nix     # system-manager overrides (optional)
│   │       ├── user.nix       # Username, name, email, GitHub username
│   │       └── home.nix       # Per-host HM overrides (optional)
│   └── aarch64-linux/
│       └── <hostname>/...
│
├── templates/                 # Host templates (copied by add-host task)
│   ├── darwin/
│   │   ├── default.nix
│   │   └── home.nix
│   └── linux/
│       ├── system.nix
│       └── home.nix
│
├── modules/                   # System-level configuration modules
│   ├── common/
│   │   └── cache.nix          # Shared binary cache URLs and public keys
│   ├── darwin/
│   │   ├── host.nix           # Shared account and home wiring
│   │   ├── work-mac.nix       # Work Mac services
│   │   ├── container.nix      # Container plugin registration
│   │   ├── config.nix         # nix-darwin Nix daemon settings
│   │   ├── fonts.nix          # Darwin-only system fonts
│   │   ├── system.nix         # macOS defaults (Dock, Finder, trackpad...)
│   │   └── apps.nix           # Homebrew and App Store catalog
│   └── linux/
│       └── system.nix         # system-manager: SSH, users, packages
│
├── home/                      # Home-manager (user-level) configuration
│   ├── activation/            # Writable TOML and SSH config helpers
│   ├── darwin.nix             # macOS entry point
│   ├── linux.nix              # Linux entry point
│   ├── common/
│   │   ├── default.nix        # Aggregator: imports all shared modules
│   │   ├── core.nix           # CLI tools
│   │   ├── shell.nix          # Zsh prompt and Starship config
│   │   ├── ls.zsh             # BSD time sorting for eza
│   │   ├── git.nix            # git, gh
│   │   ├── mise.nix           # mise configuration
│   │   ├── helix.nix          # Helix editor
│   │   ├── herdr.nix          # Herdr preferences
│   │   └── htop.nix           # htop config
│   └── darwin/                # macOS-only modules
│       ├── container.nix      # Login agent and Compose settings
│       ├── container.zsh      # Interactive runtime selection
│       ├── work-mac.nix       # Work tools and SSH hosts
│       ├── ghostty.nix        # Ghostty terminal
│       ├── ssh.nix            # Bitwarden Desktop SSH agent config
│       └── zed.nix            # Zed editor
│
├── files/
│   ├── scripts/
│   │   ├── bw-lock            # Lock Bitwarden CLI
│   │   ├── bw-unlock          # Unlock Bitwarden CLI
│   │   └── rund               # Run in disposable Ubuntu container
│   └── workflows/             # macOS Finder Quick Actions
│
├── docs/                      # mdBook documentation (this site)
│   ├── book.toml
│   ├── theme/
│   └── src/
│
└── .github/workflows/
    ├── ci.yml                 # Validate: config eval and build checks
    ├── cache-refresh.yml      # Refresh flake.lock, warm caches, auto-merge
    ├── hk.yml                 # Lint: hk checks on PRs
    └── docs.yml               # Deploy: mdBook to GitHub Pages
```
