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
    └── USMBDEROSER/        ← auto-discovered as darwinConfigurations.USMBDEROSER
        ├── default.nix     ← system config (required)
        └── user.nix        ← user identity (required)
```

The template imports `darwinHost` with the host directory. The flake supplies
the path to `modules/darwin/host.nix` through easy-hosts. This module loads
`user.nix` for both system and Home Manager settings and imports `home.nix`
when present. Both work Macs import `workMac` as well. This keeps shared
modules outside the discovery tree.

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
