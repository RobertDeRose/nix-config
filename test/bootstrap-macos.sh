#!/usr/bin/env bash
# Run a real macOS switch over SSH in a disposable Apple Silicon VM.
set -euo pipefail

source scripts/lib.sh
source test/lib.sh
source test/bootstrap-source.sh

host=${1:-ci-bootstrap}
if [[ $(uname -s) != Darwin || $(uname -m) != arm64 ]] || ! command -v tart > /dev/null; then
  echo "Requires Apple Silicon macOS and Tart (brew install openai/tools/tart)." >&2
  exit 1
fi
if ! valid_hostname "$host"; then
  echo "Expected a single DNS label for the test hostname." >&2
  exit 1
fi
resolve_bootstrap_source

vm="$(new_guest_name)"
work=$(mktemp -d)
runner=
cloned=false

# Stop only the foreground Tart process started by this test.
# Globals:
#   vm: Clone to stop.
#   runner: PID of its tart run process. Cleared once it has exited.
stop_vm() {
  if [[ -n $runner ]]; then
    if kill -0 "$runner" 2> /dev/null; then
      tart stop "$vm" --timeout 15 || kill "$runner" 2> /dev/null || true
    fi
    wait "$runner" || true
    runner=
  fi
}

# Delete the clone and temporary keys from the EXIT trap.
# Globals:
#   vm: Clone to delete.
#   cloned: Whether this run created it.
#   work: Directory of temporary keys.
# Outputs:
#   An error to stderr if the clone is left behind.
# Returns:
#   1 if the clone or the keys cannot be deleted.
cleanup() {
  local status=0
  trap '' INT TERM HUP
  stop_vm
  if $cloned && ! tart delete "$vm"; then
    echo "Failed to delete Tart VM $vm" >&2
    status=1
  fi
  rm -rf "$work" || status=1
  return "$status"
}
completed=false
trap 'finish_run cleanup' EXIT
trap 'exit 130' INT TERM HUP

# Boot the clone without a window.
# Globals:
#   vm: Clone to boot.
#   runner: Set to the PID of its tart run process.
start_vm() {
  tart run "$vm" --no-graphics --no-clipboard < /dev/null &
  runner=$!
}

# Run a readiness check, but end the wait early once Tart has exited.
# Globals:
#   runner: PID of the tart run process.
# Arguments:
#   Readiness command.
# Returns:
#   The command's status, or zero if Tart is no longer running.
ready_or_exited() {
  ! kill -0 "$runner" 2> /dev/null || "$@"
}

# Wait for the guest agent on setup boot or SSH on the logged-out boot.
# Globals:
#   vm: Clone to name in the error.
#   runner: PID of its tart run process.
# Arguments:
#   Command that succeeds once the guest is ready.
# Outputs:
#   On failure, an error and the output of one last attempt.
# Returns:
#   1 if the guest exits or is not ready in time.
wait_for_guest() {
  if ! wait_until 180 ready_or_exited "$@" || ! kill -0 "$runner" 2> /dev/null; then
    echo "Guest $vm failed to become ready for $1." >&2
    "$@" || true
    return 1
  fi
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
completed=true
