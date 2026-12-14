#!/usr/bin/env bash
# Run a real macOS switch over SSH in a disposable Apple Silicon VM.
set -euo pipefail

host=${1:-ci-bootstrap}
if [[ $(uname -s) != Darwin || $(uname -m) != arm64 ]] || ! command -v tart > /dev/null; then
  echo "Requires Apple Silicon macOS and Tart (brew install openai/tools/tart)." >&2
  exit 1
fi
if [[ ! $host =~ ^[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$ ]]; then
  echo "Expected a single DNS label for the test hostname." >&2
  exit 1
fi
# shellcheck disable=SC1091 # hk checks the shared branch helper separately.
source test/bootstrap-source.sh

vm="nix-test-$(uuidgen | tr '[:upper:]' '[:lower:]')"
work=$(mktemp -d)
runner=
cloned=false

# Stop only the foreground Tart process started by this test.
stop_vm() {
  if [[ -n $runner ]]; then
    if kill -0 "$runner" 2> /dev/null; then
      tart stop "$vm" --timeout 15 || kill "$runner" 2> /dev/null || true
    fi
    wait "$runner" || true
    runner=
  fi
}

cleanup() {
  local status=$?
  trap '' INT TERM HUP
  stop_vm
  if $cloned && ! tart delete "$vm"; then
    echo "Failed to delete Tart VM $vm" >&2
    status=1
  fi
  rm -f "$work/id" "$work/id.pub" "$work/known_hosts"
  rmdir "$work"
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP

start_vm() {
  tart run "$vm" --no-graphics --no-clipboard < /dev/null &
  runner=$!
}

# Wait for the guest agent on setup boot or SSH on the logged-out boot.
wait_for_guest() {
  local deadline=$((SECONDS + 180))
  until "$@" > /dev/null 2>&1; do
    if ! kill -0 "$runner" 2> /dev/null || ((SECONDS >= deadline)); then
      echo "Guest $vm failed to become ready for $1." >&2
      "$@" || true
      return 1
    fi
    sleep 2
  done
}

echo "==> Cloning macOS for $vm"
TART_NO_AUTO_PRUNE=1 tart clone "${TART_MACOS_IMAGE:-ghcr.io/cirruslabs/macos-tahoe-base:latest}" "$vm"
cloned=true
tart set "$vm" --disk-size 120
ssh-keygen -q -t ed25519 -N '' -f "$work/id"

# The base image starts its guest agent at GUI login. Use that first session
# only to arrange key-based access and disable automatic login in the clone.
start_vm
wait_for_guest tart exec "$vm" /usr/bin/true
# shellcheck disable=SC2016 # The guest expands HOME and positional arguments.
tart exec "$vm" /bin/bash -ec '
  test "$(id -un)" = admin
  sudo -n defaults delete /Library/Preferences/com.apple.loginwindow autoLoginUser
  mkdir -p "$HOME/.ssh"
  chmod 700 "$HOME/.ssh"
  echo "$1" >> "$HOME/.ssh/authorized_keys"
  chmod 600 "$HOME/.ssh/authorized_keys"
  sync
' _ "$(cat "$work/id.pub")"
key=$(tart exec "$vm" /bin/cat /etc/ssh/ssh_host_ed25519_key.pub)
printf '%s %s\n' "$vm" "$key" > "$work/known_hosts"
stop_vm

echo "==> Booting $vm without a GUI login"
start_vm
ip=$(tart ip "$vm" --wait 120)
remote=(ssh -F /dev/null -o BatchMode=yes -o ConnectTimeout=5 -o IdentitiesOnly=yes
  -o ServerAliveInterval=30 -o ServerAliveCountMax=3
  -o "HostKeyAlias=$vm" -o "UserKnownHostsFile=$work/known_hosts"
  -o StrictHostKeyChecking=yes -i "$work/id" "admin@$ip")
wait_for_guest "${remote[@]}" true

echo "==> Testing $REPO at $BRANCH as $host"
{
  printf 'export REPO=%q BRANCH=%q\n' "$REPO" "$BRANCH"
  printf 'host=%q\n' "$host"
  cat test/macos-guest.sh
} | "${remote[@]}" /usr/bin/caffeinate -i /bin/bash -s
echo "macOS bootstrap passed."
