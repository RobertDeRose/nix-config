#!/usr/bin/env bash
# Build and activate the system and Home Manager configurations of this Linux host.
# Usage: switch-linux.sh HOST [NIX_FLAG...]
# The flags go to every nix build. Of these, system-manager only receives
# --show-trace and --verbose, because its CLI has its own options.
# HOME_MANAGER_USER names the managed account when another account runs this.
set -euo pipefail

# shellcheck source=scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
host="${1:?Missing hostname}"
shift
repo="$(git rev-parse --show-toplevel)"

# Find the account that the host manages, and check that this run may activate it.
# Globals:
#   repo, host: Configuration to read.
#   HOME_MANAGER_USER: Account to activate (default: the current one).
#   user, home: Set to the managed account and its home directory.
# Outputs:
#   The problem to stderr.
# Returns:
#   Non-zero if the account can't be activated.
resolve_account() {
  local account requested
  account="$(managed_account "$repo" "$host")" || return
  user="${account%%$'\n'*}"
  home="${account#*$'\n'}"
  requested="${HOME_MANAGER_USER:-$(id -un)}"
  if [[ $requested != "$user" ]]; then
    echo "ERROR: Host '$host' manages '$user', but activation requested '$requested'." >&2
    echo "       Run as '$user' or set HOME_MANAGER_USER=$user." >&2
    return 1
  fi
  check_account "$user" "$home"
}

# An unusable account must stop the run before the system changes.
resolve_account

echo "==> Activating system configuration..."
nix build "${NIX_FLAGS[@]}" "$@" --out-link "$repo/result" "$repo#system-manager"
# system-manager builds the system flake separately from its own CLI. It puts
# the attribute in a Nix expression, where a name like 1node needs the quotes.
switch=(switch --flake "$repo#\"$host\"" --sudo)
for flag in "$@"; do
  case "$flag" in
    --show-trace) switch+=(--nix-option show-trace true) ;;
    --verbose) switch+=(--verbose) ;;
  esac
done
run_system_manager "$repo/result/bin/system-manager" "${switch[@]}"

echo "==> Activating home-manager configuration..."
nix build "${NIX_FLAGS[@]}" "$@" --out-link "$repo/.hm-result" "$repo#homeConfigurations.\"$host\".activationPackage"
# A different account may not be able to traverse the caller's checkout.
activate_home "$user" "$home" "$(readlink -f "$repo/.hm-result/activate")"
