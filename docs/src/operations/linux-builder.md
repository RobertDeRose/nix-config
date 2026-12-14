# Linux Builder

The work Macs use [nix-hex-box](https://robertderose.github.io/nix-hex-box/)
to build `aarch64-linux` derivations with Apple Container. This builder does
not provide `x86_64-linux` builds.

The flake imports the builder module on every Mac. The work profile in
`modules/darwin/work-mac.nix` enables it. To opt in on another Apple Silicon
Mac, add this block to its `default.nix`.

```nix
services.container-builder = {
  enable = true;
  cpus = 4;
  memory = "8G";
  maxJobs = 2;
  cli.completions.enable = true;
};
```

Apply with `mise run nix:switch`. Check the machine with `hb builder status`
and run a smoke build with `hb builder test`. The builder is available as
`container-builder` to Nix. For recovery, see
[Troubleshooting](../reference/troubleshooting.md).
