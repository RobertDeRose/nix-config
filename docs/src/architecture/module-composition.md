# Module Composition

## System modules

The flake loads `modules/darwin/config.nix` (Nix daemon), `system.nix`
(macOS defaults and fonts), `apps.nix` (Homebrew catalog) and `container.nix`
(plugin registration). `modules/darwin/host.nix` connects the discovered
user and optional home overrides. Work Macs also import `work-mac.nix` for
shared services and user settings.

Linux has its own system-manager module in `modules/linux/system.nix`.
Both platforms read cache settings from `modules/common/cache.nix`.

## User modules

`home/common/default.nix` imports shared Home Manager modules for CLI tools,
Git, mise, Helix, Herdr, htop and the shell. It configures Worktrunk on both
platforms. `home/darwin.nix` imports the Apple Container, Ghostty, SSH and Zed
modules. `home/linux.nix` adds headless tools and supplies the Linux home path.

Keep shared defaults in the corresponding module and
[per-host overrides](../customization/per-host-overrides.md) in the host
directory. See the [module reference](../reference/modules.md) for details.

## Using packages from flake inputs

Home Manager receives `inputs` through `extraSpecialArgs`. A module can consume
a package directly without adding a `perSystem.packages` export. For example,
`home/common/herdr.nix` uses the built-in Home Manager module and preserves
a writable config.

```nix
{ pkgs, inputs, ... }:
{
  programs.herdr = {
    enable = true;
    package = inputs.llmagents.packages.${pkgs.stdenv.hostPlatform.system}.herdr;
    mutableSettings = true;
    settings.onboarding = false;
  };
}
```

For tools without a Home Manager module, put the package in `home.packages`.
Import a new module from the shared or platform-specific entry point according
to where the tool runs. The flake exports `system-manager` separately because
the activation and deployment tasks build it directly.
