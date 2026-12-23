# Host Discovery

Hosts are auto-discovered from the filesystem. No manual registration in
`flake.nix` is needed.

## macOS Hosts (easy-hosts)

[easy-hosts](https://github.com/tgirlcloud/easy-hosts) scans
`hosts/<arch>-darwin/<hostname>/` directories and generates `darwinConfigurations`
entries automatically.

```
hosts/
└── aarch64-darwin/
    └── <hostname>/         ← auto-discovered as darwinConfigurations.<hostname>
        ├── default.nix     ← system config (required)
        ├── user.nix        ← user identity (required)
        └── home.nix        ← per-host HM overrides (optional)
```

easy-hosts copies `hosts/` to its own store path, so a host cannot import
modules by a relative path such as `../../modules`. The flake passes the shared
modules as arguments instead:

- `darwinHost` is `modules/darwin/host.nix`. The template imports it with the
  host's own directory. It loads `user.nix` for both system and Home
  Manager settings and imports `home.nix` when present.
- `workMac` is `modules/darwin/work-mac.nix`, the profile that work Macs import.
- `hmDarwinModule` is `home/darwin.nix`. Only hosts made from an older template
  import it directly.

## Linux Hosts (custom discovery)

Linux hosts use a similar directory convention under `systems/`:

```
systems/
├── x86_64-linux/
│   └── <hostname>/
│       ├── system.nix      ← system-manager overrides (optional)
│       ├── user.nix        ← user identity (required)
│       └── home.nix        ← per-host HM overrides (optional)
└── aarch64-linux/
    └── <hostname>/
        └── ...
```

easy-hosts assumes all `*-linux` directories are NixOS, but these are Ubuntu
machines using system-manager. So `flake.nix` contains custom logic to scan
`systems/` and generate `systemConfigs` + `homeConfigurations`.

Hostnames must be unique across Linux architectures. The system and home
outputs share the same required `user.nix`.
