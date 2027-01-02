# Architecture Overview

This repo manages two distinct platform configurations through a unified Nix
flake. The architecture splits into three layers:

1. **System configuration** -- OS-level settings, packages, services, and daemons.
2. **User configuration** -- dotfiles, shell, editor, and CLI tools via home-manager.
3. **Host discovery** -- automatic detection of host directories without manual flake
   registration.

## Platform Split

**macOS** uses [nix-darwin](https://github.com/nix-darwin/nix-darwin) for system config.
Home-manager runs as a nix-darwin module, so a single `darwin-rebuild switch` applies
both system and user changes.

**Linux** (Ubuntu headless servers) uses
[system-manager](https://github.com/numtide/system-manager) for system config and
home-manager as a standalone tool. These are applied separately because system-manager
is not NixOS -- it manages config files and services on an existing distro.
system-manager takes its packages from its own nixpkgs revision. See
[Updating Inputs](../operations/day-to-day.md#updating-inputs).

## Module Layers

```
flake.nix
├── modules/common/        Binary cache data for both platforms
├── modules/darwin/        Nix daemon, macOS defaults, fonts, Homebrew, container
│                          plugins, host wiring and the work profile
├── modules/linux/         system-manager: SSH, users, packages, Nix settings
├── home/common/           Cross-platform: shell, Git, editor, tools
├── home/darwin.nix        macOS entry point
├── home/darwin/           macOS shell, Git, SSH, GUI tools, Apple Container, work settings
├── home/linux.nix         Linux entry point
├── hosts/<arch>-darwin/   Per-host macOS settings
└── systems/<arch>-linux/  Per-host Linux settings
```

See the sub-pages for details on each layer.
