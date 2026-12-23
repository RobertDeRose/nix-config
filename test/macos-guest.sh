#!/usr/bin/env bash
# Bootstrap a disposable Mac. Sent over SSH by bootstrap-macos.sh.
# Never run this on a real Mac: it installs Nix and activates a new system.
set -euo pipefail
: "${REPO:?}" "${BRANCH:?}" "${host:?}"
if [[ $(uname -s) != Darwin || $(id -un) != admin ]]; then
  echo "Expected the admin account in the macOS guest." >&2
  exit 1
fi

# Exit if anyone is logged in at the console. A delayed automatic login could
# otherwise turn this into a GUI test.
# Outputs:
#   An error to stderr if a GUI session exists.
require_headless() {
  if launchctl print "gui/$(id -u)" > /dev/null 2>&1; then
    echo "Refusing to test with a GUI session." >&2
    exit 1
  fi
}
require_headless
export PATH="/opt/homebrew/bin:$PATH"
if [[ -e /nix/receipt.json ]] || command -v nix > /dev/null; then
  echo "Expected a guest without Nix." >&2
  exit 1
fi
sudo -n true
# With CI set, activation only evaluates the host instead of switching to it.
unset CI
git clone --branch "$BRANCH" "https://github.com/$REPO.git" "$HOME/nix-config"
cd "$HOME/nix-config"
git config user.name "Tart Test User"
git config user.email "admin@localhost"

# add-host preserves these files. Keep the guest's overrides beside the
# template because easy-hosts may copy the host tree separately. The VM has no
# Apple account or GUI login. See docs/src/operations/tart-testing.md, step 3.
dir="hosts/aarch64-darwin/$host"
mkdir "$dir"
cp templates/darwin/default.nix "$dir/template.nix"
cp modules/darwin/apps.nix "$dir/apps.nix"
cat > "$dir/default.nix" << 'NIX'
{ lib, username, ... }:
let
  apps = import ./apps.nix { inherit username; };
in
{
  imports = [ ./template.nix ];
  homebrew.masApps = lib.mkForce { };
  homebrew.casks = lib.mkForce (lib.remove "tailscale-app" apps.homebrew.casks);
  home-manager.users.${username}.launchd.agents.container-system-start.domain = "user";
}
NIX

bash ./bootstrap.sh "$host" < /dev/null
require_headless
test -f /nix/receipt.json
test -f "$dir/user.nix"
test -f /run/current-system/darwin-version
test /run/current-system -ef result

echo "==> Switching again"
# Steps that edit existing files do nothing on the first switch. Only a new
# shell has Nix on PATH.
/bin/zsh -lc 'mise run nix:switch' < /dev/null
test /run/current-system -ef result

echo "==> Waiting for Apple Container"
source test/lib.sh
if ! wait_until 120 container system status; then
  cat "$HOME/Library/Logs/container-system-start.log" >&2
  exit 1
fi
