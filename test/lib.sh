#!/usr/bin/env bash
# Helpers shared by the disposable guest harnesses. Source from Bash.

# shellcheck disable=SC2034 # The harnesses and the mise test:image task read this.
TEST_IMAGE=local/nix-config-test-linux:24.04

# Generate a unique name, so cleanup can only ever match this run's guest.
# Outputs:
#   The guest name.
# Returns:
#   Non-zero if no unique name can be generated.
new_guest_name() {
  local id
  id="$(uuidgen)" || return
  printf 'nix-test-%s\n' "$id" | tr '[:upper:]' '[:lower:]'
}

# Retry a command every second until it succeeds, discarding its output.
# Arguments:
#   $1: Seconds after which no further attempt starts.
#   Remaining arguments: command to run at least once.
# Returns:
#   Zero once the command succeeds, or 1 on timeout.
wait_until() {
  local deadline=$((SECONDS + $1))
  shift
  until "$@" > /dev/null 2>&1; do
    ((SECONDS < deadline)) || return 1
    sleep 1
  done
}

# Clean up from an EXIT trap and fail a run that stopped before its end.
# When `set -u` stops a script, Bash 3.2 enters the trap with status 0.
# Globals:
#   completed: Set to false before the trap and to true as the last step.
# Arguments:
#   Cleanup command.
# Returns:
#   Exits with the run's status, or 1 if a run without an error is incomplete or
#   its cleanup fails.
finish_run() {
  local status=$?
  # shellcheck disable=SC2154 # The harness sets completed.
  "$completed" || ((status)) || status=1
  "$@" || ((status)) || status=1
  exit "$status"
}
