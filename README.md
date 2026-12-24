# nix-config

My reproducible system configuration for **macOS (Apple Silicon)** and **headless Ubuntu**, built with
[Nix flakes](https://wiki.nixos.org/wiki/Flakes), [nix-darwin](https://github.com/nix-darwin/nix-darwin),
[system-manager](https://github.com/numtide/system-manager) and
[home-manager](https://github.com/nix-community/home-manager). Tasks run through [mise](https://mise.jdx.dev).

## Bootstrap a machine

```bash
curl -sSfL https://raw.githubusercontent.com/RobertDeRose/nix-config/main/bootstrap.sh | bash -s -- my-host
```

Replace `my-host` with the machine's short hostname. Read [Bootstrapping](docs/src/operations/bootstrapping.md)
first: it covers what to prepare on a Mac, forks and existing checkouts.

After that, apply changes with `mise run nix:switch` and list the other tasks with `mise tasks`.

## Documentation

| I want to | Page |
|---|---|
| Understand the design | [Introduction](docs/src/introduction.md), [Architecture](docs/src/architecture/overview.md) |
| Find a file or module | [Project Structure](docs/src/reference/project-structure.md), [Module Reference](docs/src/reference/modules.md) |
| Add or customize a host | [Adding a New Host](docs/src/customization/adding-a-host.md), [Per-Host Overrides](docs/src/customization/per-host-overrides.md) |
| Run everyday tasks | [Day-to-Day Commands](docs/src/operations/day-to-day.md), [Task Reference](docs/src/reference/tasks.md) |
| Deploy to a Linux server | [Remote Deployment](docs/src/operations/remote-deployment.md) |
| Change this repo | [Testing](docs/src/operations/testing.md), [Git Hooks](docs/src/reference/git-hooks.md), [CI Pipeline](docs/src/reference/ci.md) |
| Fix a problem | [Troubleshooting](docs/src/reference/troubleshooting.md) |

Run `mise run docs:serve` to read the documentation as a site.
