# Remote Deployment

`nix:deploy` builds a Linux host's system and Home Manager configurations on
this machine and activates both on the host over SSH.

```bash
mise run nix:deploy <user@host-or-ssh-alias> [config-name]
```

Without a config name, the task uses the host's own short hostname. Add
`--debug` for verbose output and Nix traces.

## Prerequisites

- **A host configuration** in `systems/<arch>-linux/<config-name>/`. See
  [Adding a New Host](../customization/adding-a-host.md).
- **A GitHub username** in its `user.nix`, for an account with at least one
  public SSH key. The host authorizes those keys for the managed account.
- **A managed account** in `user.nix` that isn't `root`. After the system
  switch, it must exist with the home directory that Home Manager expects.
- **SSH access as root, as the managed account or as another account with
  passwordless sudo.** If key authentication fails, the task runs
  `ssh-copy-id`, so a password is enough the first time.
- **A builder for the host's architecture.** The [Linux Builder](./linux-builder.md)
  covers `aarch64-linux`. For `x86_64-linux`, configure another remote builder.

## What It Does

1. Checks the host configuration, usernames and GitHub keys before it touches
   the host.
2. Sets up Nix on the host, as described below.
3. Builds the system configuration here, copies it over and switches
   system-manager. If the SSH user isn't root, system-manager asks for the
   sudo password.
4. Builds Home Manager here, copies it over, checks the managed account and
   its home directory, and activates it as that account.

## Remote Nix Setup

Every deployment runs `scripts/setup-remote-nix.sh` on the host.

- If the host has no Nix, it installs upstream Nix with `curl`.
- If `nix` or `nix-store` was missing from the `PATH` of a noninteractive SSH
  session, it links both from `/nix/var/nix/profiles/default/bin` into
  `/usr/local/bin`. For a nonstandard installation, put both commands on that
  `PATH` yourself and retry.
- It adds the SSH user to `extra-trusted-users` in `/etc/nix/nix.conf`, so the
  host accepts the copied builds, and adds the shared
  [binary caches](../architecture/nix-toolchain.md#binary-caches). Then it
  restarts the Nix daemon. Deployment stops if the restart fails.

Setup only adds missing settings. When a cache is dropped from this repo,
remove its entry from the host's `nix.conf` by hand.

## SSH Keys

On macOS, keys come from the
[Bitwarden SSH agent](https://bitwarden.com/help/ssh-agent/), configured in
`home/darwin/ssh.nix`.

On the host, a service from `modules/linux/system.nix` copies the managed
account's keys from `github.com/<username>.keys` to `/etc/ssh/authorized_keys.d/`.
If GitHub is unreachable, it keeps the last copy.
