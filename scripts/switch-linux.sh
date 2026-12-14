#!/usr/bin/env bash
# Apply a local Linux host. The caller supplies the host and Nix build flags.
set -euo pipefail

host="${1:?Missing hostname}"
shift
repo="$(git rev-parse --show-toplevel)"

# Resolve the account before the first build or system switch. Keep this
# assignment separate so a failed validation stops both activation paths.
account="$(mise run hm-user "$host")"
user="${account%%$'\n'*}"
home="${account#*$'\n'}"
group="$(id -gn "$user")"

echo "==> Activating system configuration..."
nix build "$@" --out-link "$repo/result" "$repo#system-manager"
# system-manager builds the system flake separately from its own CLI.
switch=(switch --flake "$repo#$host" --sudo)
for flag in "$@"; do
  case "$flag" in
    --show-trace) switch+=(--nix-option show-trace true) ;;
    --verbose) switch+=(--verbose) ;;
  esac
done
"$repo/result/bin/system-manager" "${switch[@]}"

echo "==> Activating home-manager configuration..."
nix build "$@" --out-link "$repo/.hm-result" "$repo#homeConfigurations.$host.activationPackage"
sudo install -d -m755 -o "$user" -g "$group" "/nix/var/nix/profiles/per-user/$user"

# A different account may not be able to traverse the caller's checkout.
activate="$(readlink -f "$repo/.hm-result/activate")"
activation=(env USER="$user" HOME="$home" HOME_MANAGER_BACKUP_EXT=hm_bak
  PATH="/nix/var/nix/profiles/default/bin:/run/current-system/sw/bin:$PATH" "$activate")
if [[ $(id -un) != "$user" ]]; then
  exec sudo -u "$user" "${activation[@]}"
fi
exec "${activation[@]}"
