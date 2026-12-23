# Module Composition

## System modules

On macOS the flake loads four modules from `modules/darwin/`: `config.nix`
(Nix daemon), `system.nix` (macOS defaults and fonts), `apps.nix` (Homebrew
catalog) and `container.nix` (container plugin registration). The template adds
`host.nix`, which connects its user and optional home overrides. Work Macs also
import `work-mac.nix`. [Host Discovery](./host-discovery.md) explains how hosts
reach these two modules.

Linux has its own system-manager module in `modules/linux/system.nix`.
Both platforms read their [binary caches](./nix-toolchain.md#binary-caches)
from `modules/common/cache.json`.

## User modules

`home/common/default.nix` imports the shared Home Manager modules.
`home/darwin.nix` and `home/linux.nix` import that file and add the
platform-specific parts, so shared modules need no platform checks.

Keep shared defaults in the corresponding module and
[per-host overrides](../customization/per-host-overrides.md) in the host
directory. See the [module reference](../reference/modules.md) for details.

### Zsh startup order

Modules add to `~/.zshrc` through `programs.zsh.initContent` with these orders.

| Order | Content |
|-------|---------|
| 970 | Shared setup from `home/common/shell.nix` |
| 980 | Platform and profile additions from `home/darwin/` |
| 990 | Prompt |
| 1000 (default) and later | Everything else, such as Worktrunk and the container wrapper |

### Writable application settings

Some applications save settings to their own TOML file, so Home Manager must not
replace it with a read-only link. Shared modules receive a `seedToml` argument
for these files. It returns an activation step that fills in missing keys.

```nix
{ config, seedToml, ... }:
{
  home.activation.exampleConfig = seedToml {
    path = "${config.xdg.configHome}/example/config.toml";
    defaults.telemetry = false;
  };
}
```

Pass `lock = true` if the application locks `<path>.lock` while it saves. The
step keeps comments and existing values. It leaves symlinks and read-only files
alone, and it fails on invalid TOML, which you must fix before retrying.

## Adding packages

Enable a Home Manager module if one exists, or put the package in
`home.packages`. Import a new module from the shared or platform-specific entry
point according to where the tool runs.

Home Manager modules also receive the flake's `inputs`, so they can use a
package that an input provides. For an input named `example`:

```nix
{ pkgs, inputs, ... }:
{
  home.packages = [
    inputs.example.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];
}
```

The flake exports the `system-manager` package only because the activation and
deployment tasks build it directly.
