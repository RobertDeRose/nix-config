#!/usr/bin/env bash
# Install Nix on a deployment target if needed, and trust the SSH user.
# nix:deploy runs this on the target after lib.sh, as one Bash command.
# Arguments:
#   $1: nix.conf lines with the binary cache settings.
set -euo pipefail
cache_conf="$1"

if [[ $(id -u) != 0 ]]; then
  if ! command -v sudo > /dev/null; then
    echo "ERROR: Remote Nix setup requires root or sudo." >&2
    exit 1
  fi
  # With any rule that needs a password, sudo -v asks even if commands don't.
  sudo -n true 2> /dev/null || sudo -v
fi

if ! command -v nix > /dev/null || ! command -v nix-store > /dev/null; then
  echo "==> Preparing missing Nix tools..."
  bin=/nix/var/nix/profiles/default/bin
  # An interrupted setup can leave a complete Nix that is not on the PATH yet.
  if ! command -v nix > /dev/null && [[ ! -x $bin/nix || ! -x $bin/nix-store ]]; then
    # With a receipt, the installer does nothing and still succeeds.
    if [[ -e /nix/receipt.json ]]; then
      report_broken_nix
      exit 1
    fi
    export NIX_INSTALLER_NO_CONFIRM=true
    export NIX_INSTALLER_ENABLE_FLAKES=true
    curl -sSfL https://artifacts.nixos.org/nix-installer | sh -s -- install
  fi

  if [[ ! -x $bin/nix || ! -x $bin/nix-store ]]; then
    echo "ERROR: Expected nix and nix-store in $bin. Make both available on the SSH PATH and retry." >&2
    exit 1
  fi
  # Non-interactive SSH commands, such as nix copy, don't load the Nix profile.
  as_root mkdir -p /usr/local/bin
  as_root ln -sf "$bin/nix-store" /usr/local/bin/nix-store
  as_root ln -sf "$bin/nix" /usr/local/bin/nix

  load_nix_profile
  nix --version > /dev/null
  nix-store --version > /dev/null
  echo "==> Nix tooling is ready."
fi

user="$(id -un)"
echo "==> Ensuring Nix trusts '$user'..."
trust_nix_user "$user"
while IFS= read -r line; do
  grep -qxF -- "$line" /etc/nix/nix.conf || append_nix_conf "$line"
done <<< "$cache_conf"
if ! restart_nix_daemon; then
  report_broken_nix
  exit 1
fi
