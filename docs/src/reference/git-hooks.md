# Git Hooks

This repo uses [hk](https://hk.jdx.dev/) for pre-commit and lint checks.
The checks are configured in `hk.pkl`, and `mise.toml` pins the tools they use.
The pre-commit hook fixes what it can in the staged files. [CI](./ci.md) runs
the same checks on every file.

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

Shell and Python files are also recognized by their shebang, so the task
scripts in `mise-tasks/` are checked too.

### Formatting

| Check | Files |
|-------|-------|
| `nixfmt` | Nix |
| `shfmt` | Bash and Zsh |
| `ruff_format` | Python |
| `pkl_format` | Pkl |
| `tombi_format` | TOML |
| `mise` | mise configuration (`mise fmt`) |

### Linting

| Check | Files |
|-------|-------|
| `shellcheck` | Bash |
| `ruff` | Python |
| `tombi` | TOML |
| `actionlint` | GitHub Actions workflows |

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
