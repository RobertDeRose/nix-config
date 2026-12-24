#!/usr/bin/env bash
# Build and activate the nix-darwin configuration of this Mac.
# Usage: switch-darwin.sh HOST [NIX_FLAG...]
# The flags go to nix build and darwin-rebuild. Works before the first
# activation too, when darwin-rebuild is not on PATH yet.
set -euo pipefail

# shellcheck source=scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
host="${1:?Missing hostname}"
shift
repo="$(git rev-parse --show-toplevel)"

# An earlier run moves these files aside below. If it stopped before nix-darwin
# wrote its own nix.conf, the build still needs the installer's settings.
if [[ ! -f /etc/nix/nix.conf && -f /etc/nix/nix.conf.before-nix-darwin ]]; then
  echo "==> Restoring the Nix settings for the build step..."
  # nix.conf goes last, because its absence is what marks an unfinished run.
  for conf in /etc/nix/nix.custom.conf /etc/nix/nix.conf; do
    if [[ ! -f $conf && -f $conf.before-nix-darwin ]]; then
      sudo cp "$conf.before-nix-darwin" "$conf"
    fi
  done
  restart_nix_daemon
fi

# Build as the caller: sudo drops the GitHub token that NIX_CONFIG carries.
nix build "${NIX_FLAGS[@]}" "$@" --out-link "$repo/result" "$repo#$(system_attribute "$host")"

# nix-darwin refuses to overwrite a nix.conf that it didn't write, which is the
# case on the first run and after reinstalling Nix.
if [[ -f /etc/nix/nix.conf ]] && ! grep -qF nix-darwin /etc/nix/nix.conf; then
  echo "==> Moving /etc/nix/nix.conf aside for nix-darwin first-run..."
  sudo mv /etc/nix/nix.conf /etc/nix/nix.conf.before-nix-darwin
fi
# nix-darwin never manages nix.custom.conf, so keep one added after the first run.
if [[ ! -e /run/current-system/darwin-version && -f /etc/nix/nix.custom.conf ]]; then
  echo "==> Moving /etc/nix/nix.custom.conf aside for nix-darwin first-run..."
  sudo mv /etc/nix/nix.custom.conf /etc/nix/nix.custom.conf.before-nix-darwin
fi

echo "==> Activating configuration..."
sudo "$repo/result/sw/bin/darwin-rebuild" switch --flake "$repo#$host" "$@"
