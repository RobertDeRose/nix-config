# nix-config

Reproducible system configuration for **macOS** and **Linux** using
[Nix flakes](https://wiki.nixos.org/wiki/Flakes),
[nix-darwin](https://github.com/nix-darwin/nix-darwin),
[system-manager](https://github.com/numtide/system-manager) and
[home-manager](https://github.com/nix-community/home-manager).

Built on [flake-parts](https://flake.parts), with
[easy-hosts](https://github.com/tgirlcloud/easy-hosts) discovering the macOS
hosts. Tasks are managed with [mise](https://mise.jdx.dev).

To set up a machine, start with [Bootstrapping](./operations/bootstrapping.md).

## Platforms

| Platform | System Config | User Config | Package Manager |
|----------|--------------|-------------|-----------------|
| macOS (Apple Silicon) | nix-darwin | home-manager | Homebrew + Nix |
| Ubuntu Linux (ARM64 or x86-64, headless) | system-manager | home-manager | Nix |

## Key Design Decisions

- **No `flake.nix` editing to add hosts** -- add a tracked directory under
  `hosts/` for macOS or `systems/` for Linux. See
  [Host Discovery](./architecture/host-discovery.md).
- **Shared modules, per-host overrides** -- global config in `modules/` and `home/`,
  [host-specific additions](./customization/per-host-overrides.md) in the host directory.
- **Declarative Homebrew** -- casks, brews, and Mac App Store apps are managed via Nix.
- **Consistent Ayu Mirage theme** -- terminals and editors share the same
  [color palette](./customization/theme.md).

## Upstream Documentation

- [NixOS & Flakes Book](https://nixos-and-flakes.thiscute.world/)
- [nix-darwin options](https://nix-darwin.github.io/nix-darwin/manual/)
- [home-manager options](https://nix-community.github.io/home-manager/options.xhtml)
- [system-manager](https://system-manager.net/)
- [easy-hosts options](https://flake.parts/options/easy-hosts.html)
- [mise tasks](https://mise.jdx.dev/tasks/)
