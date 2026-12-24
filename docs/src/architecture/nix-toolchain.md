# Nix Toolchain

## Nix implementations

This repo uses upstream [Nix](https://nixos.org/) (CppNix) on all supported
platforms. Darwin selects the package explicitly in
`modules/darwin/config.nix`:

```nix
nix.package = pkgs.nix;
```

Linux bootstrap and deployment also use the official upstream Nix installer.
To switch the Nix implementation on an existing Mac, change `nix.package` and
run `mise run nix:switch`. Don't use `mise run nix:uninstall` for that: a full
uninstall deletes the APFS Nix store and every generation.

## Experimental Features

This repo needs the `nix-command` and `flakes` experimental features. The
installer enables them on a new machine. After activation, they are set by
`modules/darwin/config.nix` on macOS and by the `/etc/nix/nix.custom.conf` that
`modules/linux/system.nix` writes on Linux. The switch, dry-run and deploy
tasks also pass them as flags, so they work with a Nix that lacks the setting.

## Binary Caches

`modules/common/cache.json` lists the caches and their public keys:

| Cache | Purpose |
|-------|---------|
| `cache.nixos.org` | Official NixOS cache |
| `nix-community.cachix.org` | Community packages (home-manager, etc.) |
| `robertderose.cachix.org` | Personal cache (pre-built config derivations) |

It is the only place to edit them. The macOS and Linux system modules,
`install-nix`, `nix:deploy` and the
[Cache Refresh](../reference/ci.md#cache-refresh-cache-refreshyml) workflow all
read it. The scripts parse it without `jq`, so keep each key a plain list of
strings.

The system-manager CLI adds a cache of its own to every build. `nix:switch` and
`nix:deploy` override it, so system-manager only uses the caches in the Nix
settings of the machine that builds.

## Garbage Collection

On macOS, `modules/darwin/config.nix` schedules a weekly garbage collection
that deletes generations older than seven days, then unreferenced store paths.
Linux hosts have no schedule. To clean up by hand on either platform, see
[Cleaning Up](../operations/day-to-day.md#cleaning-up).
