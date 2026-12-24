# CI Pipeline

## Validate (`ci.yml`)

Validation runs for pushes to the default branch, pull requests and reusable
workflow calls. Cache refresh invokes validation itself for its update PRs.

| Runner | Configurations built |
|---|---|
| `macos-latest` | All discovered Apple Silicon Macs |
| `ubuntu-24.04-arm` | ARM Linux system and Home Manager outputs for matching hosts |
| `ubuntu-latest` | x86 Linux system and Home Manager outputs for matching hosts |

Every runner also runs the [regression suite](../operations/testing.md#regression-suite).
A job fails if the flake has no hosts for its operating system. Linux jobs skip
hosts of the other architecture, and pass if that leaves nothing to build.

Separate jobs on `ubuntu-latest` and `macos-latest` run
`./bootstrap.sh ci-bootstrap` on the checked-out revision, in
[CI mode](../operations/bootstrapping.md#ci-mode).

## Lint (`hk.yml`)

The lint workflow runs on pull requests, manual dispatch and reusable calls.
It installs Nix and the mise tools and runs all [Git Hooks](./git-hooks.md)
checks.

## Docs (`docs.yml`)

Changes to `docs/`, `mise-tasks/docs/`, the docs workflow or `mise.toml` on the
default branch trigger an mdBook build and GitHub Pages deployment. Manual
dispatch is also available.

## Cache Refresh (`cache-refresh.yml`)

A daily or manual run updates `flake.lock` and builds on Apple Silicon,
ARM Linux and x86 Linux. The runners use the
[shared binary caches](../architecture/nix-toolchain.md#binary-caches). The
build script stages a template host when a platform has none. Outputs populate
`robertderose.cachix.org`.

If the lock changes on the default branch and all builds succeed, the workflow
opens or updates a pull request. It runs lint and validation on the update
and squash-merges after both pass.
