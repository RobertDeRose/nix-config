# CI Pipeline

## Validate (`ci.yml`)

Validation runs for pushes to the default branch, pull requests and reusable
workflow calls. Cache refresh invokes validation itself for its update PRs.

| Runner | Configurations built |
|---|---|
| `macos-latest` | All discovered Apple Silicon Macs |
| `ubuntu-24.04-arm` | ARM Linux system and Home Manager outputs for matching hosts |
| `ubuntu-latest` | x86 Linux system and Home Manager outputs for matching hosts |

The Darwin job evaluates host names separately and fails on an empty list or
evaluation error. It also runs `bash test/run.sh`, which checks activation
and bootstrap behavior in disposable directories.

Separate jobs on `ubuntu-latest` and `macos-latest` run `./bootstrap.sh ci-bootstrap`
with `CI=true` and the workflow repository as `REPO`. They use the checked-out
revision, install prerequisites, stage a template host and evaluate its targets.
They skip commits, builds and activation.

## Lint (`hk.yml`)

The lint workflow runs on pull requests, manual dispatch and reusable calls.
It installs Nix and the mise tools and runs `hk check -a`. See
[Git Hooks](./git-hooks.md) for the checks and exclusions.

## Docs (`docs.yml`)

Changes to `docs/`, the docs workflow or `mise.toml` on the default branch
trigger an mdBook build and GitHub Pages deployment. Manual dispatch is
also available.

## Cache Refresh (`cache-refresh.yml`)

A daily or manual run updates `flake.lock` and builds on Apple Silicon,
ARM Linux and x86 Linux. The cache script stages a template host when a
platform has none. Outputs populate `robertderose.cachix.org`.

If the lock changes on the default branch and all builds succeed, the workflow
opens or updates a pull request. It runs lint and validation on the update
and squash-merges after both pass.
