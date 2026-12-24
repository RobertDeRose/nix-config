#!/usr/bin/env bash
# Run a systemd guest in the foreground while a test drives it from the host.
# The client stays attached instead of using --detach, so the test never leaves
# a background guest by design. That is why it has to track the client's PID.

# shellcheck source=test/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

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
  name="$(new_guest_name)"

  trap 'container delete --force "$name" >/dev/null 2>&1 || true' EXIT
  trap 'exit 130' INT TERM HUP

  # Pass the client's PID through the pipe before exec. The right side owns
  # the result because stopping systemd can give the client a signal status.
  set +o pipefail
  # Systemd needs more than the default capabilities to mount /run and boot.
  # Nix can only sandbox builds if no part of /proc is masked or read-only.
  # shellcheck disable=SC2016 # The child shell supplies its own PID and arguments.
  bash -c 'echo "$$"; exec container run "$@" >/dev/null' _ \
    --rm --name "$name" --cap-add ALL --masked-path NONE --read-only-path NONE \
    --dns 1.1.1.1 --dns 8.8.8.8 "$@" "$TEST_IMAGE" | (
    set -o pipefail
    read -r client

    # Stop the guest from the worker's EXIT trap. If both operations fail,
    # systemd can keep the foreground client attached indefinitely. End only
    # our client, then retry deletion in the outer trap.
    # Globals:
    #   name: Guest to stop.
    #   client: PID of the foreground container client.
    # Outputs:
    #   A warning to stderr if the guest might still be running.
    # Returns:
    #   Non-zero with that warning.
    # shellcheck disable=SC2329 # Invoked by the worker's EXIT trap.
    stop_guest() {
      container stop "$name" > /dev/null 2>&1 && return 0
      container delete --force "$name" > /dev/null 2>&1 && return 0
      echo "warning: failed to stop or delete $name. Check for a leftover guest." >&2
      # The client might already have exited while we were waiting for readiness.
      if [[ $(ps -ww -p "$client" -o command=) == *" run --rm --name $name "* ]]; then
        kill -KILL "$client" 2> /dev/null || true
      fi
      return 1
    }
    completed=false
    trap 'finish_run stop_guest' EXIT
    if ! wait_until 60 container exec "$name" true; then
      echo "Timed out waiting for $name" >&2
      exit 1
    fi
    "$scenario" "$name"
    # A failed scenario still gets here if the caller disabled errexit.
    status=$?
    completed=true
    exit "$status"
  )
)
