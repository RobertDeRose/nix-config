# Day-to-Day Commands

Run tasks with [mise](https://mise.jdx.dev) from the repository. These are the
common ones. The [Task Reference](../reference/tasks.md) lists them all.

## Applying Changes

```bash
mise run nix:switch    # build and activate this machine's configuration
mise run nix:debug     # the same, with verbose output and Nix traces
mise run nix:dry-run   # show what would be built or downloaded
```

These tasks detect the platform and use the configuration named after the
machine's short hostname.

- **macOS** (`scripts/switch-darwin.sh`): builds the system as you, then
  activates it with `sudo darwin-rebuild switch`.
- **Linux** (`scripts/switch-linux.sh`): checks the managed account and its
  home, switches system-manager, then activates Home Manager. If you run it
  from another account, set `HOME_MANAGER_USER` to the managed one.

## Updating Inputs

```bash
mise run nix:up            # all flake inputs
mise run nix:up nixpkgs    # one input
```

This only changes `flake.lock`. Run `mise run nix:switch` to apply the update.

Linux system packages come from the nixpkgs revision that system-manager is
tested with. To update them, run `mise run nix:up system-manager`. Other
packages, including Home Manager's on Linux, come from the `nixpkgs` input.

## Cleaning Up

```bash
mise run nix:history      # list this machine's system generations
mise run nix:clean 30d    # delete system generations older than 30 days
mise run nix:gc 30d       # also delete other profiles' old generations and free the space
```

Both cleanup tasks keep seven days unless you pass another window, and never
delete the current generation. You can't roll back to a deleted generation.

- `nix:clean` only touches the system profile. It frees no disk space until
  the store is garbage-collected.
- `nix:gc` runs `nix-collect-garbage --delete-older-than` as root and as you.
  It deletes old generations of the system profiles and your own, including
  Home Manager, then removes every store path that nothing refers to any more.
  That includes builds and downloads from other projects without a GC root.

Macs also [collect garbage weekly](../architecture/nix-toolchain.md#garbage-collection).

## Working on the Repo

```bash
mise run nix:fmt       # format Nix files
hk check -a            # run all linters
mise run test          # run the regression tests
mise run docs:serve    # preview this documentation
```

See [Git Hooks](../reference/git-hooks.md) and [Testing](./testing.md).
