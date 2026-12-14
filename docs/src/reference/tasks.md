# Task Reference

All tasks are defined in `mise.toml` and are safest to run as
`mise run <task>`.

## Bootstrap & Host Management

| Task | Description |
|------|-------------|
| `nix:init` | Full bootstrap pipeline (`install-nix`, then `add-host`, then `activate`) |
| `add-host` | Create missing host files and commit outside CI (hidden) |
| `install-nix` | Install upstream Nix if missing (hidden) |
| `hm-user` | Validate the Linux account and home before a local switch (hidden) |
| `activate` | Activate a host config, eval-only in CI (hidden) |

## Day-to-Day

| Task | Description |
|------|-------------|
| `nix:switch` | Apply config on the current machine |
| `nix:debug` | Apply config with traces and verbose logging, including the Linux system build |
| `nix:dry-run` | Dry-run a build target or the current host config |
| `nix:check-cache` | Check whether a store path exists in configured substituters |
| `nix:deploy` | Build locally and deploy system config to a remote Linux host |

## Maintenance

| Task | Description |
|------|-------------|
| `nix:up` | Update a single flake input, or all inputs if none specified |
| `nix:history` | List system profile generations via `nix-env` |
| `nix:repl` | Open a nix repl with nixpkgs |
| `nix:clean` | Remove system generations older than a retention window |
| `nix:gc` | Garbage-collect unused store entries across the machine |
| `nix:gcroot` | List auto GC roots |
| `nix:fmt` | Format all `.nix` files with the configured formatter |
| `nix:trust` | Repair: add current user to Nix trusted-users (not part of `nix:init`) |
| `nix:uninstall` | Fully uninstall Nix from the system |

## Disposable guest tests (Apple Silicon only)

| Task | Description |
|------|-------------|
| `test:image` | Build the Apple Container Linux test image (hidden) |
| `test:bootstrap` | Run Linux bootstrap validation in an Apple container |
| `test:bootstrap:macos` | [Bootstrap a logged-out Mac over SSH in Tart](../operations/tart-testing.md) |
| `test:deploy` | Run Apple Container remote deployment validation |

## Documentation

| Task | Description |
|------|-------------|
| `docs:build` | Build the mdBook documentation site |
| `docs:serve` | Serve docs locally with hot-reload |
