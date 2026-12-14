# Git Hooks

This repo uses [hk](https://hk.jdx.dev/) for pre-commit and lint checks.
Configuration lives in `hk.pkl`. Its global exclusion for `mise.toml` also
excludes the embedded task scripts. Run `bash test/run.sh` to exercise
bootstrap, platform checks and activation logic in temporary directories.

## Setup

Hooks auto-install via the mise postinstall hook. You can also install manually:

```bash
hk install --mise
```

## Running Checks

```bash
# Run all checks
hk check -a

# Fix auto-fixable issues
hk fix -a
```

## Configured Checks

### Formatting

| Check | Files | What it does |
|-------|-------|-------------|
| `nixfmt` | `**/*.nix` | Format Nix files |
| `shfmt` | `**/*.sh` | Format shell scripts |
| `pkl_format` | `**/*.pkl` | Format Pkl files |
| `tombi_format` | `**/*.toml` | Format TOML files |
| `tombi` | `**/*.toml` | Lint TOML files |
| `actionlint` | `.github/workflows/*.yml` | Lint GitHub Actions |
| `shellcheck` | `**/*.sh` | Lint shell scripts |

### Security & Hygiene

| Check | What it does |
|-------|-------------|
| `detect-private-key` | Catch accidentally committed private keys |
| `check-merge-conflict` | Detect merge conflict markers |
| `check-added-large-files` | Prevent large file commits |
| `byte_order_marker` | Detect UTF-8 BOM |
| `check_case_conflict` | Detect case-only filename conflicts |
| `check_executables_have_shebangs` | Ensure executable files have shebangs |
| `check_symlinks` | Validate symlink targets exist |

### Whitespace

| Check | What it does |
|-------|-------------|
| `trailing-whitespace` | Remove trailing whitespace |
| `mixed-line-ending` | Enforce consistent line endings |
| `newlines` | Ensure files end with newline |
