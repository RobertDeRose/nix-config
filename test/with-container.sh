#!/usr/bin/env bash
# Run a systemd guest in the foreground while a test drives it from the host.

# Run a test against a fresh disposable guest, stopping it on success or error.
# Arguments:
#   $1: Shell function to call with the generated container name.
#   Remaining arguments: additional container run options.
# Returns:
#   The test status, or a failure if the guest never became ready.
with_test_container() (
  set -euo pipefail
  # The subshell scopes these variables. Bash 3.2 drops function locals
  # before running EXIT traps, which would lose the guest name and PID.
  scenario="$1"
  shift
  name="nix-test-$(uuidgen | tr '[:upper:]' '[:lower:]')"

  (
    trap 'container stop "$name" >/dev/null 2>&1 || container delete --force "$name" >/dev/null 2>&1 || true' EXIT
    for _ in {1..60}; do
      if container exec "$name" true > /dev/null 2>&1; then
        "$scenario" "$name"
        exit 0
      fi
      sleep 1
    done
    echo "Timed out waiting for $name" >&2
    exit 1
  ) &
  worker=$!
  trap 'kill "$worker" 2>/dev/null || true; container delete --force "$name" >/dev/null 2>&1 || true' EXIT
  trap 'exit 130' INT TERM HUP

  # systemd may exit by signal after container stop. The worker reports the
  # test result independently of that shutdown status.
  container run --rm --name "$name" --dns 1.1.1.1 --dns 8.8.8.8 "$@" \
    local/nix-config-test-linux:24.04 > /dev/null || true
  wait "$worker"
)
