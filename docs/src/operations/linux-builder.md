# Linux Builder

The work Macs use [nix-hex-box](https://robertderose.github.io/nix-hex-box/)
to build `aarch64-linux` derivations with Apple Container. This builder does
not provide `x86_64-linux` builds.

The flake imports the builder module on every Mac, and the work profile
enables it. To opt in on another Apple Silicon Mac, add this line to its
`default.nix`.

```nix
services.container-builder.enable = true;
```

`modules/darwin/work-mac.nix` shows how to set the CPU, memory and job limits.
Its values suit an M1 Pro without nested virtualization, where more parallel
NixOS VM tests time out or exhaust the guest's memory. Choose limits that
match the other Mac.

Apply with `mise run nix:switch`. Check the machine with `hb builder status`
and run a smoke build with `hb builder test`. The builder is available as
`container-builder` to Nix. For recovery, see
[Troubleshooting](../reference/troubleshooting.md).
