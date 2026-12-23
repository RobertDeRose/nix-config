# Adding a New Host

Adding a host requires **no `flake.nix` editing**. Drop a directory into the
right place and it's auto-discovered.

## Quick Way (mise task)

From any machine with mise installed:

```bash
mise run add-host <hostname> [os] [arch]
```

- `os` accepts `darwin` or `linux` (defaults to current machine)
- `arch` defaults to the current machine. macOS requires `aarch64`.
  Linux accepts `aarch64` and `x86_64`. Specify both arguments for a different platform.

To set the identity yourself, for example when adding a host for another
account, pass any of these flags:

```bash
mise run add-host <hostname> linux x86_64 \
  --user jdoe \
  --fullname "Jane Doe" \
  --email jdoe@example.com \
  --github jdoe
```

A Linux host lets the SSH keys of its GitHub account log in as the managed
user, who has passwordless sudo. For a new Linux host, the task therefore asks
for the GitHub username and suggests the owner of `origin`. To skip the
question, pass `--github` or run `git config --global github.user <username>`.
Without a terminal, one of the two is required. A new macOS host uses the owner
of `origin` without asking, and so does CI.

The task leaves hosts with a committed `user.nix` untouched. For a new host,
it collects the other identity details from Git settings or prompts, switches
to `host/<hostname>`, copies the template, writes `user.nix` and commits the
new files. In CI it stages the files without switching branches or committing.

If `host/<hostname>` already exists, for example from an earlier attempt, it
must contain the current commit. Otherwise the task stops before it changes
anything and shows how to update or delete that branch.

## Manual Way

### macOS Host

```bash
mkdir -p hosts/aarch64-darwin/<hostname>
cp templates/darwin/* hosts/aarch64-darwin/<hostname>/
```

Then create `hosts/aarch64-darwin/<hostname>/user.nix` with the machine's
identity fields:

```nix
{
  username = "jdoe";
  fullname = "Jane Doe";
  useremail = "jdoe@example.com";
  githubUsername = "jdoe";
}
```

### Linux Host

```bash
mkdir -p systems/x86_64-linux/<hostname>
cp templates/linux/* systems/x86_64-linux/<hostname>/
```

Then create `systems/x86_64-linux/<hostname>/user.nix` the same way.

## Testing

For a manual host, run `git add` on the new directory before evaluation. Flakes
read tracked files. Commit and push the scaffold before bootstrapping another
machine, which clones it from GitHub. If it is not on `main`, set `BRANCH` there.

```bash
# macOS -- build without activating
nix build '.#darwinConfigurations."<hostname>".system'

# Linux system-manager
nix build '.#systemConfigs."<hostname>"'

# Linux home-manager
nix build '.#homeConfigurations."<hostname>".activationPackage'
```

## Activating

On a new machine, use [Bootstrap](../operations/bootstrapping.md). On an
already configured machine whose short hostname matches the directory, run
`mise run nix:switch`. On Linux the managed account must exist with its
configured home directory before activation.
