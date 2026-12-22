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
  homebrew.brews = [ "ffmpeg" ];
  system.defaults.dock.autohide = lib.mkForce false;
}
```

Keep `workMac` in the imports of a work Mac. It provides the work
[Dock apps, services and home settings](../reference/modules.md#modulesdarwinwork-macnix).
The template for other Macs leaves it out.

### Dock apps

The shared Dock apps come in ordered groups, so a host can place its own apps
between them with `lib.mkOrder`. A plain list joins the default group.

| Order | Apps |
|-------|------|
| 1000 (default) | ChatGPT through Mail |
| 1100 | Outlook and Teams, from `workMac` |
| 1200 | Messages |
| 1300 | Cisco Secure Client, from `workMac` |
| 1400 | Siri AI and System Settings |

```nix
system.defaults.dock.persistent-apps = lib.mkOrder 1250 [
  "/Applications/Example.app"
];
```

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
