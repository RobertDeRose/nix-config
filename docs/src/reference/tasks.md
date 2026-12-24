# Task Reference

Run a task with `mise run <task>`, and add `--help` to see its arguments and
flags. `mise tasks` lists the public tasks, and `mise tasks --hidden` includes
the internal ones.

One-line tasks are defined in `mise.toml`. The others are executable scripts in
`mise-tasks/`, where a nested path becomes the task name: `mise-tasks/nix/switch`
is `nix:switch`. In a script, `#MISE` lines hold the settings and `#USAGE` lines
the arguments.

## Bootstrap & Host Management

| Task | Description |
|------|-------------|
| `nix:init <hostname>` | Full bootstrap pipeline (`install-nix`, then `add-host`, then `activate`) |
| `add-host [hostname] [os] [arch]` | [Create missing host files](../customization/adding-a-host.md) and commit outside CI (hidden) |
| `install-nix` | Install upstream Nix if missing (hidden) |
| `activate [hostname]` | Activate a host config, eval-only in CI (hidden) |

## Day-to-Day

| Task | Description |
|------|-------------|
| `nix:switch` | [Apply the config](../operations/day-to-day.md#applying-changes) on the current machine |
| `nix:debug` | Same as `nix:switch`, with traces and verbose output |
| `nix:dry-run [target]` | Dry-run a flake target, by default the current host's system config |
| `nix:check-cache <path>` | Check whether a store path exists in configured substituters |
| `nix:deploy <host> [name]` | [Build here and deploy](../operations/remote-deployment.md) the system and Home Manager configs to a remote Linux host |

## Maintenance

| Task | Description |
|------|-------------|
| `nix:up [input]` | Update a single flake input, or all inputs if none specified |
| `nix:history` | List system profile generations |
| `nix:repl` | Open a Nix REPL with nixpkgs |
| `nix:clean [older_than]` | [Delete old system generations](../operations/day-to-day.md#cleaning-up) |
| `nix:gc [older_than]` | [Delete old system and user generations](../operations/day-to-day.md#cleaning-up) and unreferenced store paths |
| `nix:gcroot` | List auto GC roots |
| `nix:fmt` | Format all `.nix` files with the configured formatter |
| `nix:trust` | Repair a Nix that `install-nix` did not set up: trust the current user in `/etc/nix/nix.conf` and restart the daemon. Refuses if the system configuration manages that file |
| `nix:uninstall` | Fully uninstall Nix from the system. On Linux, accounts get the distribution's login shells back. The host name, time zone, locale, SSH key and sudo settings stay as they are |

## Tests

The `test:*` guest tests need an Apple Silicon Mac. See
[Testing](../operations/testing.md).

| Task | Description |
|------|-------------|
| `test` | Run the regression suite with stubbed system commands |
| `test:image` | Build the Linux test image (hidden) |
| `test:bootstrap [hostname]` | Bootstrap a disposable Linux guest |
| `test:deploy` | Deploy to a disposable Linux guest |
| `test:bootstrap:macos [hostname]` | [Bootstrap a disposable macOS guest](../operations/tart-testing.md) |

## Documentation

The docs tasks need macOS or x86-64 Linux.

| Task | Description |
|------|-------------|
| `docs:build` | Build the mdBook documentation site |
| `docs:serve [port]` | Serve docs locally with hot-reload |
