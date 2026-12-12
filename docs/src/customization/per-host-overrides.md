# Per-Host Overrides

Use `default.nix` on macOS and `system.nix` on Linux for system settings.
Use `home.nix` beside `user.nix` for user packages, aliases and files.

## System settings

For example, a Mac can add a package and override the shared Dock setting
by keeping the template import and setting an explicit priority.

```nix
{ darwinHost, lib, ... }:
{
  imports = [ (import darwinHost ./.) ];
  homebrew.brews = [ "mosquitto" ];
  system.defaults.dock.autohide = lib.mkForce false;
}
```

Keep `workMac` in the imports of a work Mac. It already provides Mosquitto and
the [Linux builder](../operations/linux-builder.md). The template for other
Macs includes neither.

## User settings

```nix
{ pkgs, ... }:
{
  home.packages = [ pkgs.spotify-player ];
  home.shellAliases.projects = "cd ~/projects";
}
```

## How definitions combine

- Lists such as `home.packages` and `homebrew.brews` concatenate.
- Attribute sets combine according to their option types. For example, two
  different aliases can coexist, but conflicting values for one alias may fail.
- Equal-priority scalar settings must agree. Use `lib.mkDefault` for a shared
  fallback or `lib.mkForce` for a deliberate host override.

Stage new files with `git add` so the flake can see them. Rebuild as described
in [Adding a Host](./adding-a-host.md).
